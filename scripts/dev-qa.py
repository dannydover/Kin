#!/usr/bin/env python3
"""Run the Kin Dev simulator gate: build once, test groups on fresh simulators in parallel.

Local checks only. This never signs, archives, installs, uploads or touches production Kin.
Results stay outside the repository. See Development/LocalRelease.md, step 2.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import datetime
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import threading

ROOT = Path(__file__).resolve().parents[1]
SCHEME, CONFIGURATION = 'Kin Dev', 'Dev'
DEV_UI_RUNNER = 'com.intriguingideas.Kin.dev.uitests.xctrunner'
DENIED_TEST = 'KinUITests/ContactExportUITests/testDeniedOrLimitedAccessLinksToKinSettings'
FULL_GROUPS = ('unit', 'ui-0', 'ui-1', 'ui-2', 'ui-3')
RESULTS = ('Passed', 'Failed', 'Skipped', 'Expected Failure')
print_lock = threading.Lock()


def say(message):
    with print_lock:
        print(f"[{datetime.datetime.now():%H:%M:%S}] {message}", flush=True)


def run(command, log=None, check=True, env=None):
    if log:
        with open(log, 'ab') as handle:
            done = subprocess.run(command, cwd=ROOT, stdout=handle, stderr=subprocess.STDOUT, env=env)
    else:
        done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    if check and done.returncode:
        detail = f'see {log}' if log else (done.stderr or done.stdout).strip()[-400:]
        raise RuntimeError(f"{' '.join(map(str, command[:4]))} failed: {detail}")
    return done


def output(command):
    return run(command).stdout.strip()


def load_shards():
    spec = importlib.util.spec_from_file_location('shards', ROOT / 'scripts/ci-test-shards.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def tally(report):
    """Count finalized test cases by result and list every one that did not pass."""
    counts = dict.fromkeys(RESULTS, 0)
    others, identifiers = [], []

    def visit(node, suite):
        if node.get('nodeType') == 'Test Case':
            result = node.get('result')
            if result not in counts:
                raise ValueError(f'Unfinished or unknown test result: {result}')
            counts[result] += 1
            name = f"{suite}/{node.get('nodeIdentifier') or node.get('name')}"
            identifiers.append(name)
            if result != 'Passed':
                others.append((result, name))
            return
        if node.get('nodeType') in ('Unit test bundle', 'UI test bundle'):
            suite = node.get('name', suite)
        for child in node.get('children', []):
            visit(child, suite)

    nodes = report.get('testNodes')
    if not isinstance(nodes, list):
        raise ValueError('Missing XCTest test tree')
    for node in nodes:
        visit(node, '')
    return counts, others, identifiers


def newest_ios_runtime():
    runtimes = json.loads(output(['xcrun', 'simctl', 'list', 'runtimes', '-j']))['runtimes']
    ios = [r for r in runtimes if r.get('platform') == 'iOS' and r.get('isAvailable')]
    if not ios:
        raise RuntimeError('No available iOS simulator runtime')
    return max(ios, key=lambda r: tuple(int(p) for p in r['version'].split('.')))['identifier']


def simulator_exists(udid):
    devices = json.loads(output(['xcrun', 'simctl', 'list', 'devices', '-j']))['devices']
    return any(d['udid'] == udid for group in devices.values() for d in group)


def run_group(group, selection, grant_contacts, options, runfile, photo, out):
    """Create a fresh simulator, run one selection on it, then delete only that simulator."""
    udid = output(['xcrun', 'simctl', 'create', f'KinDevQA-{options.tag}-{group}',
                   options.device_type, options.runtime])
    record = {'group': group, 'simulator': udid, 'selected': selection}
    try:
        record.update(test_group(group, selection, grant_contacts, options, runfile, photo, out, udid))
    except RuntimeError as error:
        record['problem'] = str(error)
    finally:
        run(['xcrun', 'simctl', 'shutdown', udid], check=False)
        run(['xcrun', 'simctl', 'delete', udid], check=False)
        record['simulator_deleted'] = not simulator_exists(udid)
    say(f"{group}: finished, xcodebuild exit {record.get('xcodebuild_exit', 'none: ' + record.get('problem', ''))}")
    return record


def test_group(group, selection, grant_contacts, options, runfile, photo, out, udid):
    log = out / f'{group}.log'
    run(['xcrun', 'simctl', 'bootstatus', udid, '-b'], log=log)
    run(['xcrun', 'simctl', 'addmedia', udid, str(photo)], log=log)
    env = None
    if grant_contacts:
        # The runner creates synthetic contacts; Kin Dev asks for access at export review,
        # and a system prompt there would block the Contacts export tests.
        for bundle in (DEV_UI_RUNNER, options.app_bundle):
            run(['xcrun', 'simctl', 'privacy', udid, 'grant', 'contacts', bundle], log=log)
    else:
        # The denied-Contacts test skips unless the app is denied and the runner is told so.
        run(['xcrun', 'simctl', 'privacy', udid, 'revoke', 'contacts', options.app_bundle], log=log)
        env = dict(os.environ, TEST_RUNNER_KIN_TEST_CONTACT_SETTINGS='denied')
    say(f'{group}: testing on {udid}')
    done = run(['xcodebuild', '-xctestrun', str(runfile),
                '-destination', f'platform=iOS Simulator,id={udid}',
                '-parallel-testing-enabled', 'NO', '-collect-test-diagnostics', 'never',
                '-resultBundlePath', str(out / f'{group}.xcresult'),
                *[f'-only-testing:{item}' for item in selection],
                'test-without-building'], log=log, check=False, env=env)
    return {'xcodebuild_exit': done.returncode}


def finalize(record, out, shards):
    """Read the finalized result bundle; a missing or unreadable bundle is 'not run'."""
    group, bundle = record['group'], out / f"{record['group']}.xcresult"
    try:
        summary = json.loads(output(['xcrun', 'xcresulttool', 'get', 'test-results', 'summary',
                                     '--path', str(bundle)]))
        tests = json.loads(output(['xcrun', 'xcresulttool', 'get', 'test-results', 'tests',
                                   '--path', str(bundle)]))
        (out / f'{group}-summary.json').write_text(json.dumps(summary))
        (out / f'{group}-tests.json').write_text(json.dumps(tests))
        counts, others, identifiers = tally(tests)
        if sum(counts.values()) != summary.get('totalTestCount'):
            raise ValueError('Test tree and summary counts disagree')
        if not identifiers:
            raise ValueError('No tests ran')
        if all(item.count('/') == 2 and item.startswith('KinUITests/') for item in record['selected']):
            shards.verify_test_ids(tests, record['selected'])
        record.update(counts=counts, others=others, complete=True)
    except (RuntimeError, ValueError, KeyError) as error:
        record.update(complete=False, problem=str(error))
    return record


def release_check(out):
    """Unsigned Release compile and static validation; independent of the simulator tests."""
    try:
        run(['scripts/build-unsigned-device.sh'], log=out / 'release-build.log')
        run([sys.executable, 'scripts/check-release.py',
             'DerivedData/Build/Products/Release-iphoneos/Kin.app'], log=out / 'release-check.log')
        return 'passed'
    except RuntimeError as error:
        return f'failed ({error})'


def write_summary(out, header, records, release, focused):
    total = dict.fromkeys(RESULTS, 0)
    lines = [f'### Kin Dev simulator results ({"selected tests only" if focused else "full suite"})', '']
    lines += [f'- {key}: {value}' for key, value in header.items()]
    lines += [f'- Unsigned Release build and check-release.py: {release}', '',
              '| Group | Passed | Failed | Skipped | Expected failure | Complete | Simulator deleted |',
              '| --- | --- | --- | --- | --- | --- | --- |']
    notes, denied_passed = [], False
    for record in records:
        counts = record.get('counts', dict.fromkeys(RESULTS, 0))
        if record['group'] == 'denied-contacts':
            denied_passed = record.get('complete') and counts['Passed'] == 1
        for key in RESULTS:
            total[key] += counts[key]
        lines.append(f"| {record['group']} | {counts['Passed']} | {counts['Failed']} | {counts['Skipped']} "
                     f"| {counts['Expected Failure']} | {'yes' if record.get('complete') else 'NOT RUN'} "
                     f"| {'yes' if record.get('simulator_deleted') else 'NO'} |")
        if not record.get('complete'):
            notes.append(f"- {record['group']}: not run or unfinished: {record.get('problem', 'unknown')}")
        notes += [f"- {result}: `{name}` ({record['group']})" for result, name in record.get('others', [])]
    lines += [f"| Total | {total['Passed']} | {total['Failed']} | {total['Skipped']} | {total['Expected Failure']} | | |", '']
    if focused:
        lines.append('Tests outside this selection were not run.')
    if denied_passed:
        lines.append(f'`{DENIED_TEST}` skips where Contacts is granted; it passed in the denied-contacts group.')
    lines += ['', 'Did not pass:', *(notes or ['- none'])]
    text = '\n'.join(lines) + '\n'
    (out / 'summary.md').write_text(text)
    # The denied-Contacts test is expected to skip once, in the UI group where Contacts is granted.
    allowed_skips = 1 if denied_passed else 0
    clean = (all(r.get('complete') and r.get('simulator_deleted') for r in records)
             and total['Failed'] == 0 and total['Expected Failure'] == 0
             and total['Skipped'] <= allowed_skips and release in ('passed', 'not requested'))
    return clean


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--jobs', type=int, default=4, help='simulators to run at once (default 4)')
    parser.add_argument('--only', action='append', default=[], metavar='TEST_ID',
                        help='focused pass: run only this test, e.g. KinUITests/FamilyTreeUITests/testName; repeatable')
    parser.add_argument('--results', type=Path, help='private results folder outside the repository')
    parser.add_argument('--device-type', default='com.apple.CoreSimulator.SimDeviceType.iPhone-17')
    parser.add_argument('--runtime', help='simulator runtime identifier (default: newest installed iOS)')
    parser.add_argument('--allow-dirty', action='store_true',
                        help='focused passes only: allow uncommitted changes, recorded in the summary')
    parser.add_argument('--skip-release-build', action='store_true')
    parser.add_argument('--repo', type=Path, help='Kin checkout to test (default: the one containing this script)')
    options = parser.parse_args()
    focused = bool(options.only)
    if options.repo:
        global ROOT
        ROOT = options.repo.resolve()
    if options.jobs < 1:
        parser.error('--jobs must be at least 1')
    if options.allow_dirty and not focused:
        parser.error('--allow-dirty is only for focused passes; the full gate needs the exact candidate commit')

    dirty = bool(output(['git', 'status', '--porcelain']))
    if dirty and not options.allow_dirty:
        sys.exit('Working tree is not clean; commit or stash first (or use --allow-dirty with --only).')
    sha = output(['git', 'rev-parse', 'HEAD'])
    settings = json.loads(output(['xcodebuild', '-project', 'Kin.xcodeproj', '-scheme', SCHEME,
                                  '-configuration', CONFIGURATION, '-showBuildSettings', '-json']))[0]['buildSettings']
    version, build = settings['MARKETING_VERSION'], settings['CURRENT_PROJECT_VERSION']
    options.runtime = options.runtime or newest_ios_runtime()
    options.tag = sha[:7]
    options.app_bundle = settings['PRODUCT_BUNDLE_IDENTIFIER']
    stamp = datetime.datetime.now().strftime('%Y%m%d-%H%M%S')
    out = (options.results or Path.home() / 'Library/Developer/KinQA' / f'{version}-{build}-{sha[:7]}' / stamp).resolve()
    if ROOT in out.parents or out == ROOT:
        sys.exit('Keep results outside the repository.')
    out.mkdir(parents=True)
    header = {
        'Commit': sha + (' with uncommitted changes' if dirty else ''),
        'Tree': output(['git', 'rev-parse', 'HEAD^{tree}']),
        'Scheme': f'{SCHEME} ({CONFIGURATION}), {settings["PRODUCT_BUNDLE_IDENTIFIER"]} {version} ({build})',
        'Xcode': output(['xcodebuild', '-version']).replace('\n', ', '),
        'Simulator': f'{options.device_type.rsplit(".", 1)[-1]}, {options.runtime.rsplit(".", 1)[-1]}, one fresh per group',
        'Results': str(out),
    }
    say(f'Results: {out}')

    shards = load_shards()
    if focused:
        known = set(shards.discover())
        unknown = [item for item in options.only if item.startswith('KinUITests/') and item not in known]
        if unknown:
            sys.exit(f'Unknown UI test: {", ".join(unknown)}')
        plan = [('focused', options.only, options.only != [DENIED_TEST])]
    else:
        plan = [(group, shards.selections(group), True) for group in FULL_GROUPS]
        union = sorted(item for group, selection, _ in plan if group != 'unit' for item in selection)
        if union != shards.discover():
            sys.exit('UI groups do not cover the full UI test inventory.')
        plan.append(('denied-contacts', [DENIED_TEST], False))

    say('Repository guard and script tests')
    run([sys.executable, 'scripts/check-repository.py'], log=out / 'guards.log')
    run([sys.executable, '-m', 'unittest', 'discover', '-s', 'scripts/tests', '-q'], log=out / 'guards.log')
    photo = out / 'kin-synthetic-photo.png'
    run([sys.executable, 'scripts/create-simulator-photo.py', str(photo)])

    with ThreadPoolExecutor(max_workers=options.jobs + 1) as pool:
        release = None
        if not (focused or options.skip_release_build):
            say('Unsigned Release build started alongside the tests')
            release = pool.submit(release_check, out)
        say('Building Kin Dev for testing')
        derived = out / 'DerivedData'
        run(['xcodebuild', '-project', 'Kin.xcodeproj', '-scheme', SCHEME, '-configuration', CONFIGURATION,
             '-destination', 'generic/platform=iOS Simulator', '-derivedDataPath', str(derived),
             'build-for-testing', 'CODE_SIGNING_ALLOWED=NO'], log=out / 'build-for-testing.log')
        runfiles = list((derived / 'Build/Products').glob('*.xctestrun'))
        if len(runfiles) != 1:
            sys.exit(f'Expected one .xctestrun, found {len(runfiles)}')
        gate = threading.Semaphore(options.jobs)

        def guarded(item):
            with gate:
                try:
                    return run_group(item[0], item[1], item[2], options, runfiles[0], photo, out)
                except RuntimeError as error:
                    return {'group': item[0], 'selected': item[1], 'problem': str(error),
                            'simulator_deleted': True}

        records = [finalize(record, out, shards) if 'xcodebuild_exit' in record else record
                   for record in pool.map(guarded, plan)]
        release_result = release.result() if release else 'not requested'

    clean = write_summary(out, header, records, release_result, focused)
    print('\n' + (out / 'summary.md').read_text())
    sys.exit(0 if clean else 1)


if __name__ == '__main__':
    main()
