"""Offline release checks. No Apple account, machine credentials or Xcode upload required."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path
import plistlib
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
from uuid import UUID

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
import kin_asc as asc
import kin_store as store

spec = spec_from_file_location('release_cli', SCRIPTS / 'app-store-connect.py')
cli = module_from_spec(spec)
spec.loader.exec_module(cli)


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.api = Mock(target='dev', id='1', app='/v1/apps/1')
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)
        quiet = patch('builtins.print')
        quiet.start()
        self.addCleanup(quiet.stop)

    def test_private_profile_is_parsed_without_sourcing_a_shell(self):
        key = self.folder / 'test key.p8'
        key.touch(mode=0o600)
        env = self.folder / 'credentials.env'
        env.write_text(f"export ASC_ISSUER_ID={UUID(int=1)}\nexport ASC_KEY_ID=EXAMPLE123\n"
                       f"export ASC_PRIVATE_KEY_PATH='{key}'\nexport KIN_APPLE_ID=2\nexport KIN_DEV_APPLE_ID=1\n")
        env.chmod(0o600)
        with patch.object(asc, 'PROFILE', self.folder):
            self.assertEqual(asc.profile()['KIN_DEV_APPLE_ID'], '1')
            key.chmod(0o644)
            with self.assertRaises(asc.Refused):
                asc.profile()
            key.chmod(0o600)
            env.write_text(env.read_text() + 'some-command\n')
            with self.assertRaises(asc.Refused):
                asc.profile()

    def test_wrong_app_fails_before_other_requests(self):
        with patch.object(asc.API, 'get', return_value={
                'data': {'id': '1', 'attributes': {'bundleId': asc.BUNDLES['production']}}}):
            with self.assertRaises(asc.Refused):
                asc.API('dev', {'KIN_DEV_APPLE_ID': '1'})

    def test_pagination_preserves_filters_and_rejects_other_hosts(self):
        api = object.__new__(asc.API)
        link = 'https://' + asc.HOST + '/v1/builds?cursor=next'
        api.get = Mock(side_effect=[{'data': [1], 'links': {'next': link}}, {'data': [2]}])
        filters = {'filter[app]': '1'}
        self.assertEqual(list(api.rows('/v1/builds', **filters)), [1, 2])
        api.get.assert_called_with('/v1/builds', limit=200, cursor='next', **filters)
        api.get = Mock(return_value={'data': [], 'links': {'next': link.replace(asc.HOST, 'invalid.example')}})
        with self.assertRaises(asc.Refused):
            list(api.rows('/v1/builds'))
        api.get.assert_called_once()

    def test_rejected_request_never_retries_unscoped_or_logs_body(self):
        api = object.__new__(asc.API)
        api.app, api.config = '/v1/apps/1', {}
        with patch.object(asc, 'token', return_value='sensitive') as signer, \
                patch.object(asc.http.client, 'HTTPSConnection') as client:
            client.return_value.getresponse.return_value.status = 403
            with self.assertRaises(asc.Refused) as error:
                api.get('/v1/builds', **{'filter[app]': '1', 'limit': 1})
            signer.assert_called_once_with({}, '/v1/builds?filter[app]=1')
            self.assertNotIn('sensitive', str(error.exception))

    def test_number_checks_pending_uploads_and_old_trains_numerically(self):
        self.api.rows.side_effect = lambda path, **kw: (
            [{'attributes': {'version': n}} for n in ['9', '10', '2']] if path == '/v1/builds'
            else [{'attributes': {'cfBundleVersion': '11'}}])
        for n in ('9', '10', '11'):
            with self.assertRaises(asc.Refused):
                cli.check_number(self.api, n)
        cli.check_number(self.api, '12')

    def build(self, state='IN_BETA_TESTING', train='1.2', expired=False):
        return {'data': [{'id': 'build', 'attributes': {'processingState': 'VALID', 'expired': expired,
                'buildAudienceType': 'INTERNAL_ONLY', 'version': '9'}, 'relationships': {
                    'preReleaseVersion': store.relationship('preReleaseVersions', 'v'),
                    'buildBetaDetail': store.relationship('buildBetaDetails', 'd')}}],
                'included': [{'type': 'preReleaseVersions', 'id': 'v',
                              'attributes': {'version': train, 'platform': 'IOS'}},
                             {'type': 'buildBetaDetails', 'id': 'd',
                              'attributes': {'internalBuildState': state}}]}

    def test_invalid_train_compliance_expired_and_pending(self):
        for page in [self.build(train='1.20'), self.build(expired=True), self.build('MISSING_EXPORT_COMPLIANCE')]:
            self.api.get.return_value = page
            with self.assertRaises(asc.Refused):
                cli.lookup_build(self.api, '1.2', '9')
        self.api.get.return_value = self.build('PROCESSING')
        with self.assertRaises(asc.Refused):
            cli.status(self.api, '1.2', '9', 0)
        self.api.rows.assert_not_called()

    def test_internal_group_requires_exact_membership_and_testers(self):
        group = {'id': 'group', 'attributes': {'name': cli.GROUP, 'isInternalGroup': True}}
        for members, builds, expected in [([{}], ['other'], None), ([{}], ['build'], 'build')]:
            self.api.get.side_effect = [self.build(), {'data': members}]
            self.api.rows.side_effect = [[group], [{'id': b} for b in builds]]
            self.assertEqual(cli.lookup_build(self.api, '1.2', '9'), expected)
        self.api.rows.side_effect = [[group]]
        self.api.get.side_effect = [self.build(), {'data': []}]
        with self.assertRaises(asc.Refused):
            cli.lookup_build(self.api, '1.2', '9')

    @patch.object(cli.subprocess, 'run')
    def test_upload_dry_run_explicit_approval_and_wrong_audience(self, run):
        app = self.folder / 'Products/Applications/Kin.app'
        app.mkdir(parents=True)
        bundle = asc.BUNDLES['dev']
        (app / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleVersion': '9',
            'CFBundleIdentifier': bundle, 'CFBundleShortVersionString': '1.2'}))
        args = SimpleNamespace(archive=self.folder, options=self.folder / 'options.plist',
                               export_path=self.folder / 'out', version='1.2', build='9', approve_upload=False)
        options = dict(method='app-store-connect', destination='upload', signingStyle='manual',
                       provisioningProfiles={bundle: 'test'}, testFlightInternalTestingOnly=True,
                       manageAppVersionAndBuildNumber=False)
        args.options.write_bytes(plistlib.dumps(options))
        self.api.rows.return_value = []
        self.api.config = dict(ASC_PRIVATE_KEY_PATH='test', ASC_KEY_ID='test', ASC_ISSUER_ID='test')
        cli.upload(self.api, args)
        args.approve_upload = True
        for key, value in [('testFlightInternalTestingOnly', False), ('manageAppVersionAndBuildNumber', True)]:
            args.options.write_bytes(plistlib.dumps({**options, key: value}))
            with self.assertRaises(asc.Refused):
                cli.upload(self.api, args)
        args.options.write_bytes(plistlib.dumps(options))
        args.build = '10'
        with self.assertRaises(asc.Refused):
            cli.upload(self.api, args)
        run.assert_not_called()
        args.build = '9'
        run.return_value.returncode = 0
        cli.upload(self.api, args)
        run.assert_called_once()
        self.assertIn('-authenticationKeyIssuerID', run.call_args.args[0])
        self.assertNotIn('-allowProvisioningUpdates', run.call_args.args[0])

    def test_prepare_defaults_to_preview_and_selects_automatic_release(self):
        args = SimpleNamespace(version='1.2', build='9', locale='en-US', approve_metadata=False)
        store.prepare(self.api, args, None, 'build', 'Approved')
        self.api.request.assert_not_called()
        args.approve_metadata = True
        self.api.request.return_value = {'data': {'id': 'v'}}
        self.api.rows.return_value = [{'id': 'l', 'attributes': {'locale': 'en-US'}}]
        store.prepare(self.api, args, None, 'build', 'Approved')
        create, update = self.api.request.call_args_list
        self.assertEqual(create.args, ('POST', '/v1/appStoreVersions'))
        self.assertEqual(create.kwargs['data']['data']['attributes']['releaseType'], 'AFTER_APPROVAL')
        self.assertEqual(update.args, ('PATCH', '/v1/appStoreVersionLocalizations/l'))
        self.assertEqual(update.kwargs['data']['data']['attributes'], {'whatsNew': 'Approved'})

    def test_submit_refuses_manual_release_and_changed_notes(self):
        self.api.target = 'production'
        notes = self.folder / 'notes'
        notes.write_text('Approved')
        args = SimpleNamespace(command='submit', version='1.2', build='9', locale='en-US',
                               notes=notes, approve_submit=True)
        attrs = {'appVersionState': 'PREPARE_FOR_SUBMISSION', 'releaseType': 'MANUAL'}
        record = ({'id': 'v', 'attributes': attrs}, {'id': 'b', 'attributes': {'version': '9'}})
        self.api.rows.return_value = [{'attributes': {'locale': args.locale, 'whatsNew': 'Changed'}}]
        with patch.object(store, 'version_record', return_value=record):
            for choice in ['MANUAL', 'AFTER_APPROVAL']:
                attrs['releaseType'] = choice
                with self.assertRaises(asc.Refused):
                    store.production(self.api, args, Mock(return_value='b'))
        self.api.request.assert_not_called()

    def test_existing_review_must_contain_only_the_approved_version(self):
        review = {'id': 'r', 'attributes': {'state': 'READY_FOR_REVIEW'}}
        item = {'attributes': {'state': 'READY_FOR_REVIEW'},
                'relationships': {'appStoreVersion': store.relationship('appStoreVersions', 'v')}}
        for items, target in [([], 'v'), ([item, item], 'v'), ([item], 'different')]:
            self.api.rows.side_effect = [[review], items]
            with self.assertRaises(asc.Refused):
                store.submit(self.api, target, True)
        self.api.rows.side_effect = [[review], [item]]
        store.submit(self.api, 'v', False)
        self.api.request.assert_not_called()
        self.api.rows.side_effect = [[review], [item]]
        self.api.request.return_value = {'data': {'attributes': {'state': 'WAITING_FOR_REVIEW'}}}
        store.submit(self.api, 'v', True)
        self.api.request.assert_called_once()
        self.assertEqual(self.api.request.call_args.args, ('PATCH', '/v1/reviewSubmissions/r'))

    @patch.object(store.http.client, 'HTTPSConnection')
    def test_public_lookup_checks_exact_version_without_auth(self, connection):
        response = connection.return_value.getresponse.return_value
        response.status = 200
        with patch.object(store.json, 'load', return_value={'results': [
                {'trackId': 2, 'bundleId': asc.BUNDLES['production'], 'version': '1.1'}]}):
            with self.assertRaises(asc.Refused):
                store.verify_distribution('2', '1.2', 'US')
        connection.return_value.request.assert_called_once_with('GET', '/lookup?id=2&country=us')
