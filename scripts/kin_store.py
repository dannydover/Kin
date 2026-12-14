"""Production version, public What's New, screenshot inspection and App Review."""
import http.client
import json
from pathlib import Path
import re
from urllib.parse import urlsplit

from kin_asc import BUNDLES, require

EDITABLE = ('PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW')


def relationship(kind, identifier):
    return {'data': {'type': kind, 'id': identifier}}


def write(api, kind, identifier=None, attributes=None, relationships=None):
    data = {'type': kind}
    if attributes:
        data['attributes'] = attributes
    if relationships:
        data['relationships'] = relationships
    path = '/v1/' + kind
    if identifier:
        data['id'] = identifier
        return api.request('PATCH', path + '/' + identifier, data={'data': data})['data']
    return api.request('POST', path, data={'data': data})['data']


def version_record(api, version):
    page = api.get(api.app + '/appStoreVersions', include='build',
                   **{'filter[platform]': 'IOS', 'filter[versionString]': version})
    matches = [v for v in page['data'] if v['attributes']['versionString'] == version
               and v['attributes']['platform'] == 'IOS']
    require(len(matches) <= 1 and not page.get('links', {}).get('next'), 'Ambiguous store version.')
    if not matches:
        return None, None
    row = matches[0]
    ref = row['relationships']['build']['data']
    if not ref:
        return row, None
    builds = [b for b in page['included'] if b['type'] == 'builds' and b['id'] == ref['id']]
    require(len(builds) == 1, 'Cannot verify the selected build.')
    return row, builds[0]


def localizations(api, version):
    return list(api.rows('/v1/appStoreVersions/' + version['id'] + '/appStoreVersionLocalizations'))


def localization(rows, locale):
    matches = [r for r in rows if r['attributes']['locale'] == locale]
    require(len(matches) == 1, 'Expected one existing localization for the requested locale.')
    return matches[0]


def save_preview(directory, name, image):
    require(re.fullmatch(r'[a-zA-Z0-9_-]+', name), 'Unexpected screenshot name.')
    url = urlsplit(image['templateUrl'].format(w=image['width'], h=image['height'], f='png'))
    require(url.scheme == 'https' and url.hostname.endswith('.mzstatic.com') and not url.query,
            'Unexpected Apple preview host or URL.')
    # Never forward the team token to the image CDN or follow redirects.
    connection = http.client.HTTPSConnection(url.hostname, timeout=30)
    try:
        connection.request('GET', url.path)
        response = connection.getresponse()
        require(response.status == 200 and response.getheader('Content-Type') == 'image/png',
                'Could not verify the Apple screenshot preview.')
        with (directory / (name + '.png')).open('xb') as file:
            file.write(response.read())
    finally:
        connection.close()


def inspect_storefront(api, rows, previews=None):
    if previews:
        require(previews.is_absolute() and not previews.resolve().is_relative_to(Path(__file__).resolve().parents[1]),
                'Use a new, absolute preview directory outside the checkout.')
        previews.mkdir(mode=0o700)
    count = 0
    for row in rows:
        attrs = row['attributes']
        locale = attrs['locale']
        for field in ('description', 'keywords', 'supportUrl', 'marketingUrl', 'promotionalText', 'whatsNew'):
            print(locale, field, repr(attrs.get(field) or ''))
        for group in api.rows('/v1/appStoreVersionLocalizations/' + row['id'] + '/appScreenshotSets'):
            display = group['attributes']['screenshotDisplayType']
            images = list(api.rows('/v1/appScreenshotSets/' + group['id'] + '/appScreenshots'))
            print(f'{locale} · {display} · {len(images)} screenshots')
            for position, image in enumerate(images, 1):
                data = image['attributes']
                require(data['assetDeliveryState']['state'] == 'COMPLETE', 'Screenshot processing incomplete.')
                if previews:
                    save_preview(previews, f'{locale}-{display}-{position:02}', data['imageAsset'])
                count += 1
    require(count, 'No verified screenshots for this version.')


def prepare(api, args, version, build_id, notes):
    if version:
        require(version['attributes']['appVersionState'] in EDITABLE, 'Version is no longer editable.')
        localization(localizations(api, version), args.locale)
    print(f'Plan to {"update" if version else "create"} iOS {args.version}, select build {args.build}, '
          f'AFTER_APPROVAL, replace {args.locale} What’s New.')
    if not args.approve_metadata:
        print('Dry run. No metadata written.')
        return
    attrs = {'releaseType': 'AFTER_APPROVAL'}
    links = {'build': relationship('builds', build_id)}
    if not version:
        attrs.update(platform='IOS', versionString=args.version)
        links['app'] = relationship('apps', api.id)
    version = write(api, 'appStoreVersions', version and version['id'], attrs, links)
    loc = localization(localizations(api, version), args.locale)
    write(api, 'appStoreVersionLocalizations', loc['id'], {'whatsNew': notes})
    print('Metadata updated. Run store and review the storefront before requesting approval.')


def submit(api, version_id, approved):
    pending = [r for r in api.rows(api.app + '/reviewSubmissions', **{'filter[platform]': 'IOS'})
               if r['attributes']['state'] != 'COMPLETE']
    require(len(pending) <= 1 and all(r['attributes']['state'] == 'READY_FOR_REVIEW' for r in pending),
            'Another review is active or unresolved. Inspect it before proceeding.')
    if not approved and not pending:
        print('Dry run. Would create a single-version review and submit it.')
        return
    if pending:
        review = pending[0]
    else:
        review = write(api, 'reviewSubmissions', attributes={'platform': 'IOS'},
                       relationships={'app': relationship('apps', api.id)})
        write(api, 'reviewSubmissionItems', relationships={
            'reviewSubmission': relationship('reviewSubmissions', review['id']),
            'appStoreVersion': relationship('appStoreVersions', version_id)})
    items = list(api.rows('/v1/reviewSubmissions/' + review['id'] + '/items', include='appStoreVersion'))
    require(len(items) == 1 and items[0]['attributes']['state'] == 'READY_FOR_REVIEW'
            and items[0]['relationships']['appStoreVersion']['data'] == relationship('appStoreVersions', version_id)['data'],
            'Review must contain only the exact approved iOS version.')
    if not approved:
        print('Dry run. The single-version review matches. Nothing submitted.')
        return
    result = write(api, 'reviewSubmissions', review['id'], {'submitted': True})
    print('App Review state:', result['attributes']['state'])


def verify_distribution(app_id, version, country):
    require(re.fullmatch('[a-zA-Z]{2}', country), 'Specify a two-letter storefront country code.')
    # Public lookup has a marketing version only. Check the selected build in Connect first.
    connection = http.client.HTTPSConnection('itunes.apple.com', timeout=30)
    try:
        connection.request('GET', f'/lookup?id={app_id}&country={country.lower()}')
        response = connection.getresponse()
        require(response.status == 200, 'Public Apple lookup unavailable.')
        results = json.load(response)['results']
        require(len(results) == 1 and str(results[0]['trackId']) == app_id
                and results[0]['bundleId'] == BUNDLES['production'] and results[0]['version'] == version,
                'Exact production version not verified on this storefront.')
        print(f'Kin {version} verified on the {country.upper()} storefront.')
    finally:
        connection.close()


def production(api, args, lookup_build):
    require(api.target == 'production', 'Production Kin only.')
    version, selected = version_record(api, args.version)
    if args.command == 'store':
        require(version, 'No matching production version.')
        attrs = version['attributes']
        print('Kin', args.version, '·', attrs['appVersionState'], '·', attrs['releaseType'],
              '· downloadable', attrs['downloadable'])
        require(selected and selected['attributes']['version'] == args.build, 'Selected build mismatch.')
        print('Selected build', args.build)
        inspect_storefront(api, localizations(api, version), args.previews)
        if args.require_distribution:
            require(attrs['appVersionState'] == 'READY_FOR_DISTRIBUTION' and attrs['downloadable'] is True,
                    'Apple has not confirmed distribution readiness.')
            verify_distribution(api.id, args.version, args.require_distribution)
        return
    notes = args.notes.read_text(encoding='utf-8').strip()
    require(notes, 'Supply approved public What’s New text.')
    build_id = lookup_build(api, args.version, args.build)
    require(build_id, 'Production build is not ready.')
    if args.command == 'prepare':
        prepare(api, args, version, build_id, notes)
        return
    require(args.command == 'submit' and version and selected and selected['id'] == build_id
            and selected['attributes']['version'] == args.build, 'Prepare the approved build first.')
    require(version['attributes']['appVersionState'] in EDITABLE
            and version['attributes']['releaseType'] == 'AFTER_APPROVAL',
            'Expected a reviewable version with automatic release after approval.')
    rows = localizations(api, version)
    require(localization(rows, args.locale)['attributes']['whatsNew'] == notes,
            'Public notes differ from the approved file.')
    inspect_storefront(api, rows)
    submit(api, version['id'], args.approve_submit)
