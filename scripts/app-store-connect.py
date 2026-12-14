#!/usr/bin/env python3
"""Kin's local App Store Connect release steps. Changes require an explicit approval flag."""
import argparse
import http.client
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import time

from kin_asc import API, BUNDLES, Refused, profile, require

GROUP = 'Kin Dev Internal'


def check_number(api, proposed=None):
    # Pending uploads may not have a Build yet. Include older and expired builds too.
    builds = api.rows('/v1/builds', **{'filter[app]': api.id, 'filter[preReleaseVersion.platform]': 'IOS'})
    uploads = api.rows(api.app + '/buildUploads', **{'filter[platform]': 'IOS'})
    numbers = [b['attributes']['version'] for b in builds]
    numbers.extend(u['attributes']['cfBundleVersion'] for u in uploads)
    require(all(re.fullmatch('[0-9]+', n) for n in numbers), 'Unexpected Apple build numbering.')
    highest = max(map(int, numbers), default=0)
    print(f'{api.target} · highest recorded iOS build {highest} · next {highest + 1}')
    if proposed:
        require(int(proposed) > highest, 'Choose a higher build in source before testing.')


def group_access(api, build_id):
    groups = [g for g in api.rows(api.app + '/betaGroups') if g['attributes']['name'] == GROUP]
    require(len(groups) == 1 and groups[0]['attributes']['isInternalGroup'] is True,
            'Expected one Kin Dev Internal group marked internal.')
    path = '/v1/betaGroups/' + groups[0]['id'] + '/relationships/'
    require(api.get(path + 'betaTesters', limit=1)['data'], 'Internal group has no testers.')
    return any(row['id'] == build_id for row in api.rows(path + 'builds'))


def lookup_build(api, version, number):
    filters = {'filter[app]': api.id, 'filter[preReleaseVersion.platform]': 'IOS',
               'filter[preReleaseVersion.version]': version, 'filter[version]': number}
    page = api.get('/v1/builds', include='preReleaseVersion,buildBetaDetail', **filters)
    matches = page['data']
    require(not page.get('links', {}).get('next') and len(matches) <= 1,
            'Ambiguous build result.')
    if not matches:
        uploads = api.rows(api.app + '/buildUploads', **{'filter[platform]': 'IOS',
                           'filter[cfBundleVersion]': number, 'filter[cfBundleShortVersionString]': version})
        states = {u['attributes']['state']['state'] for u in uploads}
        print('Upload', ', '.join(sorted(states)) or 'not visible yet')
        require(states != {'FAILED'}, 'Upload failed. Inspect the private upload log.')
        return None
    build = matches[0]
    attrs = build['attributes']
    included = {(r['type'], r['id']): r['attributes'] for r in page.get('included', [])}

    def related(name):
        ref = build['relationships'][name]['data']
        return included[(ref['type'], ref['id'])] if ref else {}

    train = related('preReleaseVersion')
    require(attrs['version'] == number and train.get('version') == version and train.get('platform') == 'IOS',
            'Unexpected iOS version or build from Apple.')
    internal = related('buildBetaDetail').get('internalBuildState')
    print(f"{api.target} {version} ({number}) · {attrs['processingState']} · {internal or 'pending'}")
    require(attrs['processingState'] in ('PROCESSING', 'VALID'), 'Build processing failed.')
    require(attrs['expired'] is False and internal not in ('PROCESSING_EXCEPTION', 'EXPIRED'),
            'Expired or unusable TestFlight build.')
    require(internal != 'MISSING_EXPORT_COMPLIANCE',
            'Missing compliance. The owner must complete the export declaration, then recheck.')
    if attrs['processingState'] != 'VALID' or internal not in ('READY_FOR_BETA_TESTING', 'IN_BETA_TESTING'):
        return None
    dev = api.target == 'dev'
    require(attrs['buildAudienceType'] == ('INTERNAL_ONLY' if dev else 'APP_STORE_ELIGIBLE'),
            'Unexpected build audience.')
    if dev:
        if internal != 'IN_BETA_TESTING' or not group_access(api, build['id']):
            print('Internal distribution unverified.')
            return None
        print(f'Available to {GROUP} with at least one tester. Device QA remains separate.')
    return build['id']


def status(api, version, number, wait):
    deadline = time.monotonic() + wait
    while not lookup_build(api, version, number):
        remaining = deadline - time.monotonic()
        require(remaining > 0, 'Readiness unverified. Recheck this exact build later.')
        time.sleep(min(30, remaining))


def upload(api, args):
    root = Path(__file__).resolve().parents[1]
    require(all(p.is_absolute() and not p.resolve().is_relative_to(root)
                for p in (args.archive, args.options, args.export_path)),
            'Use absolute paths outside the checkout for private release files.')
    files = list((args.archive / 'Products/Applications').glob('*.app/Info.plist'))
    require(len(files) == 1, 'Expected one app in the Xcode archive.')
    info = plistlib.loads(files[0].read_bytes())
    bundle = BUNDLES[api.target]
    require(info['CFBundleIdentifier'] == bundle and info['CFBundleVersion'] == args.build
            and info['CFBundleShortVersionString'] == args.version, 'Archive identity mismatch.')
    options = plistlib.loads(args.options.read_bytes())
    require(options.get('method') == 'app-store-connect' and options.get('destination') == 'upload'
            and options.get('manageAppVersionAndBuildNumber') is False
            and options.get('testFlightInternalTestingOnly', False) is (api.target == 'dev')
            and options.get('signingStyle') == 'manual'
            and options.get('provisioningProfiles', {}).get(bundle),
            'Review the upload options, manual profile, build numbering and TestFlight audience.')
    check_number(api, args.build)
    if not args.approve_upload:
        print('Dry run. Archive identity and export settings checked. No upload attempted.')
        return
    cfg = api.config
    # Inherit output directly so Xcode can report progress to the private terminal.
    result = subprocess.run([
        '/usr/bin/xcrun', 'xcodebuild', '-exportArchive', '-archivePath', str(args.archive),
        '-exportOptionsPlist', str(args.options), '-exportPath', str(args.export_path),
        '-authenticationKeyPath', cfg['ASC_PRIVATE_KEY_PATH'], '-authenticationKeyID', cfg['ASC_KEY_ID'],
        '-authenticationKeyIssuerID', cfg['ASC_ISSUER_ID']])
    require(result.returncode == 0, 'Xcode export failed. Check status before retrying.')
    print('Xcode finished. Verify processing with status.')


def main():
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    commands = parser.add_subparsers(dest='command', required=True)
    for name, summary in [
            ('builds', 'Check the next available iOS build number'),
            ('status', 'Check processing, compliance and internal Dev availability'),
            ('upload', 'Check a signed archive and optionally upload using Xcode'),
            ('store', 'Inspect the production version, selected build and storefront'),
            ('prepare', 'Prepare production metadata and select the approved build'),
            ('submit', 'Submit the approved production version for App Review')]:
        command = commands.add_parser(name, help=summary, allow_abbrev=False)
        if name in ('builds', 'status', 'upload'):
            command.add_argument('target', choices=BUNDLES)
        else:
            command.set_defaults(target='production')
        if name == 'builds':
            command.add_argument('--check', dest='build', help='Proposed positive build number')
        else:
            command.add_argument('version')
            command.add_argument('build')
        if name == 'status':
            command.add_argument('--wait', type=int, default=0, metavar='SECONDS')
        if name == 'upload':
            for option in ('archive', 'options', 'export-path'):
                command.add_argument('--' + option, required=True, type=Path)
            command.add_argument('--approve-upload', action='store_true')
        if name == 'store':
            command.add_argument('--previews', type=Path, help='New private directory outside the repo')
            command.add_argument('--require-distribution', metavar='COUNTRY',
                                 help='Also verify the public version in this storefront')
        if name in ('prepare', 'submit'):
            command.add_argument('--locale', required=True)
            command.add_argument('--notes', type=Path, required=True, help='Reviewed public What’s New file')
            command.add_argument('--approve-metadata' if name == 'prepare' else '--approve-submit',
                                 action='store_true')
    args = parser.parse_args()
    if args.build is not None:
        require(re.fullmatch('[1-9][0-9]*', args.build), 'Expected a positive build number.')
    if args.command != 'builds':
        require(re.fullmatch(r'[0-9]+(\.[0-9]+){1,2}', args.version), 'Invalid release version.')
    if args.command == 'status':
        require(0 <= args.wait <= 86400, 'Wait time must be between 0 and 86400 seconds.')
    api = API(args.target, profile())
    if args.command == 'builds':
        check_number(api, args.build)
    elif args.command == 'status':
        status(api, args.version, args.build, args.wait)
    elif args.command == 'upload':
        upload(api, args)
    else:
        from kin_store import production
        production(api, args, lookup_build)


if __name__ == '__main__':
    try:
        main()
    except Refused as exc:
        sys.exit(str(exc))
    except (ValueError, KeyError, TypeError, AttributeError, OSError, http.client.HTTPException,
            plistlib.InvalidFileException, subprocess.TimeoutExpired):
        sys.exit('Could not verify the profile, local files or Apple response. Check state before retrying.')
