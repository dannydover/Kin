"""Private Mac release profile and a small, Apple-only App Store Connect client."""
import base64
import http.client
import json
import os
from pathlib import Path
import re
import shlex
import stat
import subprocess
import time
from urllib.parse import parse_qs, urlencode, urlsplit
from uuid import UUID

PROFILE = Path.home() / 'Library/Application Support/KinReleases/AppStoreConnect'
HOST = 'api.appstoreconnect.apple.com'
BUNDLES = {'dev': 'com.intriguingideas.Kin.dev', 'production': 'com.intriguingideas.Kin'}


class Refused(Exception):
    """Only display messages that are safe for a release log."""


def require(condition, message):
    if not condition:
        raise Refused(message)


def check_private(path, directory=False):
    info = path.lstat()
    kind = stat.S_ISDIR if directory else stat.S_ISREG
    require(kind(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o077,
            'Use an owner-only profile directory and files without symlinks.')


def profile():
    check_private(PROFILE, directory=True)
    file = PROFILE / 'credentials.env'
    check_private(file)
    values = {}
    for line in file.read_text().splitlines():
        parts = shlex.split(line, comments=True)
        if not parts:
            continue
        require(len(parts) == 2 and parts[0] == 'export', 'Invalid profile line.')
        name, sep, value = parts[1].partition('=')
        require(sep and name not in values, 'Missing or duplicate profile field.')
        values[name] = value
    require(values.keys() == {'ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_PRIVATE_KEY_PATH',
                              'KIN_APPLE_ID', 'KIN_DEV_APPLE_ID'}, 'Check release profile fields.')
    require(re.fullmatch('[A-Z0-9]{10}', values['ASC_KEY_ID'])
            and str(UUID(values['ASC_ISSUER_ID'])) == values['ASC_ISSUER_ID'].lower(),
            'Invalid team key identifiers.')
    ids = [values['KIN_APPLE_ID'], values['KIN_DEV_APPLE_ID']]
    require(ids[0] != ids[1] and all(re.fullmatch('[1-9][0-9]*', i) for i in ids),
            'Use two distinct numeric app IDs.')
    key = Path(values['ASC_PRIVATE_KEY_PATH'])
    require(key.parent == PROFILE and key.suffix == '.p8', 'Keep the key beside credentials.env.')
    check_private(key)
    return values


def encode(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode('ascii')


def token(config, scope):
    now = int(time.time())
    header = {'alg': 'ES256', 'kid': config['ASC_KEY_ID'], 'typ': 'JWT'}
    claims = {'iss': config['ASC_ISSUER_ID'], 'iat': now - 5, 'exp': now + 90,
              'aud': 'appstoreconnect-v1'}
    if scope:
        claims['scope'] = ['GET ' + scope]
    payload = '.'.join(encode(json.dumps(part).encode()) for part in (header, claims))
    signer = Path(__file__).with_name('sign-asc.swift')
    signing_input = payload.encode() + b'\n' + Path(config['ASC_PRIVATE_KEY_PATH']).read_bytes()
    result = subprocess.run(['/usr/bin/xcrun', 'swift', str(signer)],
                            input=signing_input, capture_output=True, timeout=60)
    require(result.returncode == 0 and len(result.stdout) == 64,
            'Could not sign the request. Check Xcode, CryptoKit and the local team key.')
    return payload + '.' + encode(result.stdout)


class API:
    def __init__(self, target, config):
        self.config = config
        self.target = target
        self.id = config['KIN_DEV_APPLE_ID' if target == 'dev' else 'KIN_APPLE_ID']
        self.app = '/v1/apps/' + self.id
        record = self.get(self.app)['data']
        require(record['id'] == self.id and record['attributes']['bundleId'] == BUNDLES[target],
                'Apple app identity mismatch. Check the release profile.')

    def request(self, method, path, params=None, data=None):
        require(re.fullmatch(r'/v1/[A-Za-z0-9_/-]+', path), 'Unexpected API resource.')
        params = params or {}
        endpoint = path + ('?' + urlencode(params, safe=',') if params else '')
        scoped = {k: v for k, v in params.items() if k not in ('limit', 'cursor', 'sort')}
        scope = path + ('?' + urlencode(scoped, safe='[],') if scoped else '')
        # Apple rejects a matching GET scope for this particular relationship (403).
        # Never retry arbitrary 403s with broader credentials.
        scoped_read = method == 'GET' and path != self.app + '/buildUploads'
        jwt = token(self.config, scope if scoped_read else None)
        headers = {'Authorization': 'Bearer ' + jwt, 'Content-Type': 'application/json'}
        connection = http.client.HTTPSConnection(HOST, timeout=30)
        try:
            connection.request(method, endpoint, json.dumps(data) if data else None, headers)
            response = connection.getresponse()
            require(200 <= response.status < 300,
                    f'Apple refused {method} {path.split("/")[2]} (HTTP {response.status}). '
                    'Check access and current state before retrying.')
            return json.load(response) if response.status != 204 else None
        finally:
            connection.close()

    def get(self, path, **params):
        return self.request('GET', path, params)

    def rows(self, path, **params):
        # Keep the original host, resource and filters. Take only the cursor from Apple.
        seen = set()
        while True:
            page = self.get(path, limit=200, **params)
            require(isinstance(page['data'], list), 'Expected a list from Apple.')
            yield from page['data']
            link = page.get('links', {}).get('next')
            if not link:
                return
            url = urlsplit(link)
            cursor = parse_qs(url.query).get('cursor', [])
            require(url.scheme == 'https' and url.netloc == HOST and url.path == path
                    and len(cursor) == 1 and cursor[0] not in seen, 'Invalid pagination from Apple.')
            seen.add(cursor[0])
            params['cursor'] = cursor[0]
