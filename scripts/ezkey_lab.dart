// Drives a local EzKey clean-start stack for on-device tests (#16): creates enrollment invitations
// for the Open Authenticator lab integration, auth attempts for any enrollment, and runs the
// live-stack test.
//
// Usage (from the repository root, with the stack up):
//   scripts/with-env.sh dart scripts/ezkey_lab.dart invite [--name <enrollment name>]
//   scripts/with-env.sh dart scripts/ezkey_lab.dart attempt <enrollmentId> [--no-wait]
//   scripts/with-env.sh dart scripts/ezkey_lab.dart e2e [--device emulator-5554|windows] [--test integration_test/ezkey/enrollment_ui_test.dart]
//
// Admin API calls need a bearer token: the script logs in as the clean-start administrator and
// approves that login itself through the stack's Demo Device web UI (lab only). The token and one
// API key per integration are cached under the gitignored build/ezkey-lab/ (secrets: never commit or
// print them). Needs EzKey v0.3.1 or later: the code of an attempt selects it (EzKey ADR-0021).
// Endpoints come from EZKEY_ADMIN_API, EZKEY_INTEGRATION_API and EZKEY_DEMO_DEVICE; the
// administrator from EZKEY_ADMIN_USERNAME and EZKEY_ADMIN_ENROLLMENT_NAME.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:http/http.dart' as http;

/// The lab integration code (created on first use).
const String integrationCode = 'oa-lab';

/// The `flutter test -d` values of desktop targets, which run on this machine instead of through adb.
const Set<String> desktopDevices = {'windows', 'macos', 'linux'};

/// Where screenshots and cached secrets go.
const String labDirectory = 'build/ezkey-lab';

/// Where this instance's cached secrets go: one folder per Admin API, so a token is never sent to another instance.
final Directory stateDirectory = Directory('$labDirectory/${adminApi.host}-${adminApi.port}');

/// The Admin API base URL.
final Uri adminApi = Uri.parse(Platform.environment['EZKEY_ADMIN_API'] ?? 'http://localhost:9080');

/// The Integration API base URL.
final Uri integrationApi = Uri.parse(Platform.environment['EZKEY_INTEGRATION_API'] ?? 'http://localhost:7080');

/// The Demo Device base URL.
final Uri demoDevice = Uri.parse(Platform.environment['EZKEY_DEMO_DEVICE'] ?? 'http://localhost:8083');

/// The clean-start administrator.
final String adminUsername = Platform.environment['EZKEY_ADMIN_USERNAME'] ?? 'admin.docker';

/// The name of the administrator's enrollment on the Demo Device.
final String adminEnrollmentName = Platform.environment['EZKEY_ADMIN_ENROLLMENT_NAME'] ?? 'Admin Docker';

Future<void> main(List<String> arguments) async {
  final ArgParser parser = ArgParser()
    ..addCommand('invite', ArgParser()..addOption('name', defaultsTo: 'Open Authenticator lab'))
    ..addCommand(
      'attempt',
      ArgParser()..addFlag('wait', defaultsTo: true, help: 'Wait for the device decision.'),
    )
    ..addCommand(
      'e2e',
      ArgParser()
        ..addOption('device', defaultsTo: 'emulator-5554')
        ..addOption('test', defaultsTo: 'integration_test/ezkey/live_stack_test.dart'),
    );
  final ArgResults args = parser.parse(arguments);
  final ArgResults? command = args.command;
  try {
    switch (command?.name) {
      case 'invite':
        stdout.writeln(const JsonEncoder.withIndent('  ').convert(await invite(command!['name'] as String)));
      case 'attempt':
        final int enrollmentId = int.parse(command!.rest.single);
        final Map<String, dynamic> attempt = await createAttempt(enrollmentId);
        stdout.writeln(jsonEncode({'authAttemptId': attempt['authAttemptId'], 'authAttemptChallenge': attempt['authAttemptChallenge']}));
        if (command['wait'] as bool) {
          stdout.writeln('status: ${await waitForAttempt(attempt)}');
        }
      case 'e2e':
        exit(await e2e(command!['device'] as String, command['test'] as String));
      default:
        stderr.writeln('usage: dart scripts/ezkey_lab.dart <invite|attempt|e2e> ...\n${parser.usage}');
        exit(64);
    }
  } on LabException catch (ex) {
    stderr.writeln('error: ${ex.message}');
    exit(1);
  } finally {
    _client.close();
  }
}

/// Creates an enrollment invitation on the lab integration. Returns the QR code content, the
/// enrollment id and the 6-digit enrollment code.
Future<Map<String, Object>> invite(String name) async {
  final int integrationId = await labIntegrationId();
  final Map<String, dynamic> created = await adminRequest('POST', '/api/v1/enrollments', {'integrationId': integrationId, 'name': name});
  final int enrollmentId = created['enrollmentId'] as int;
  final Map<String, dynamic> details = await adminRequest('GET', '/api/v1/enrollments/$enrollmentId');
  return {
    'enrollmentId': enrollmentId,
    'enrollmentChallenge': '${created['enrollmentChallenge']}'.padLeft(6, '0'),
    // The exact JSON of the QR code, server address included, so a change of its shape shows in the lab.
    'code': details['enrollmentCode'] as String,
  };
}

/// Creates an auth attempt for [enrollmentId] through the Integration API, with an API key of the
/// enrollment's own integration. The result holds the code to type (`authAttemptChallenge`) and that
/// `integrationId`, for [waitForAttempt].
Future<Map<String, dynamic>> createAttempt(int enrollmentId) async {
  final int integrationId = (await adminRequest('GET', '/api/v1/enrollments/$enrollmentId'))['integrationId'] as int;
  final Map<String, Object?> body = {'enrollmentId': enrollmentId};
  http.Response response = await _send('POST', integrationApi.resolve('/api/v1/auth-attempts'), body, await integrationAuthorization(integrationId));
  if (response.statusCode == 401) {
    // The cached API key belongs to a previous stack (clean start): make a new one.
    response = await _send('POST', integrationApi.resolve('/api/v1/auth-attempts'), body, await integrationAuthorization(integrationId, refresh: true));
  }
  return {..._json(response, 'create auth attempt'), 'integrationId': integrationId};
}

/// Waits until the device decided [attempt] (from [createAttempt]), or it expired, and returns its status.
Future<String> waitForAttempt(Map<String, dynamic> attempt, {Duration timeout = const Duration(seconds: 120)}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (true) {
    final Map<String, dynamic> json = _json(
      await _send('GET', integrationApi.resolve('/api/v1/auth-attempts/${attempt['authAttemptId']}/wait?timeout=20&polling=1'), null, await integrationAuthorization(attempt['integrationId'] as int)),
      'wait for auth attempt',
    );
    final String status = json['status'] as String? ?? 'UNKNOWN';
    if (json['completed'] == true || DateTime.now().isAfter(deadline)) {
      return status;
    }
  }
}

/// Runs the live-stack [testPath] on [device]: invites, starts the test, creates the auth attempt
/// once the device has enrolled, hands its code to the test, and saves a screenshot under
/// build/ezkey-lab/screens/ for each `EZKEY_LAB_SCREEN <name>` line the test prints. Returns the
/// test's exit code.
Future<int> e2e(String device, String testPath) async {
  // Names are unique per integration among active enrollments, so each run gets its own.
  final Map<String, Object> invitation = await invite('Open Authenticator e2e ${DateTime.now().toIso8601String().substring(0, 19)}');
  final int enrollmentId = invitation['enrollmentId'] as int;
  stdout.writeln('invitation: enrollment $enrollmentId');
  // The attempt, and so its code, does not exist yet when the test starts: the test asks for it here.
  String? attemptCode;
  final HttpServer codeServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  codeServer.listen((request) {
    request.response.statusCode = attemptCode == null ? HttpStatus.noContent : HttpStatus.ok;
    if (attemptCode != null) {
      request.response.write(attemptCode);
    }
    request.response.close();
  });
  try {
    if (!desktopDevices.contains(device)) {
      final Uri authUrl = Uri.parse((jsonDecode(invitation['code'] as String) as Map<String, dynamic>)['authUrl'] as String);
      await reversePort(device, codeServer.port);
      if (authUrl.host == 'localhost' || authUrl.host == '127.0.0.1') {
        await reversePort(device, authUrl.port);
      }
    }
    final Process test = await Process.start(Platform.isWindows ? 'flutter.bat' : 'flutter', [
      'test',
      testPath,
      '-d',
      device,
      '--dart-define=EZKEY_LAB_ENROLLMENT_CODE=${invitation['code']}',
      '--dart-define=EZKEY_LAB_ENROLLMENT_CHALLENGE=${invitation['enrollmentChallenge']}',
      '--dart-define=EZKEY_LAB_CODE_URL=http://localhost:${codeServer.port}',
      // A desktop app reaches the stack directly; the test's default is the emulator's alias for the host.
      if (desktopDevices.contains(device)) '--dart-define=EZKEY_LAB_AUTH_URL=http://localhost:8080',
    ]);
    final Directory screens = Directory('$labDirectory/screens')..createSync(recursive: true);
    test.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      stdout.writeln(line);
      final RegExpMatch? screen = RegExp(r'EZKEY_LAB_SCREEN (\S+)').firstMatch(line);
      // Screenshots go through adb, so only from an Android device (#151: a desktop run logs the screens only).
      if (screen != null && !desktopDevices.contains(device)) {
        Process.run('adb', [
          '-s',
          device,
          'exec-out',
          'screencap',
          '-p',
        ], stdoutEncoding: null).then((result) => File('${screens.path}/${screen.group(1)}.png').writeAsBytesSync(result.stdout as List<int>));
      }
    });
    test.stderr.transform(utf8.decoder).listen(stderr.write);
    bool exited = false;
    final Future<int> exitCode = test.exitCode.whenComplete(() => exited = true);

    // The build and install take a few minutes; then the device binds and verifies.
    final DateTime deadline = DateTime.now().add(const Duration(minutes: 15));
    while (!exited && DateTime.now().isBefore(deadline)) {
      final Map<String, dynamic> enrollment = await adminRequest('GET', '/api/v1/enrollments/$enrollmentId');
      if (enrollment['enrollmentStatus'] == 'VERIFIED') {
        final Map<String, dynamic> attempt = await createAttempt(enrollmentId);
        attemptCode = '${attempt['authAttemptChallenge']}';
        stdout.writeln('auth attempt ${attempt['authAttemptId']} created');
        stdout.writeln('auth attempt status: ${await waitForAttempt(attempt)}');
        break;
      }
      await Future.any([exitCode, Future.delayed(const Duration(seconds: 3))]);
    }
    return await exitCode;
  } finally {
    await codeServer.close(force: true);
    // The device only forgets its enrollment locally, and a failed run may not get there: revoke it on the server too.
    await adminRequest('POST', '/api/v1/enrollments/$enrollmentId/revoke?reason=${Uri.encodeQueryComponent('ezkey_lab.dart e2e cleanup')}');
    stdout.writeln('enrollment $enrollmentId revoked');
  }
}

/// Makes `localhost:`[port] on the Android [device] reach the same port of this machine.
Future<void> reversePort(String device, int port) async {
  final ProcessResult result = await Process.run('adb', ['-s', device, 'reverse', 'tcp:$port', 'tcp:$port']);
  if (result.exitCode != 0) {
    throw LabException('adb reverse tcp:$port failed: ${result.stderr}');
  }
}

/// Returns the lab integration id, creating the integration when it does not exist yet.
Future<int> labIntegrationId() async {
  final Map<String, dynamic> page = await adminRequest('GET', '/api/v1/integrations?size=100');
  for (final Map<String, dynamic> integration in (page['content'] as List).cast<Map<String, dynamic>>()) {
    if (integration['code'] == integrationCode) {
      return integration['id'] as int;
    }
  }
  final Map<String, dynamic> created = await adminRequest('POST', '/api/v1/integrations', {
    'code': integrationCode,
    'name': 'Open Authenticator Lab',
    'description': 'Third-party authenticator lab (openauthenticator fork, issue #16)',
  });
  return created['id'] as int;
}

/// Sends an authenticated Admin API request, logging in again once if the cached token is refused.
Future<Map<String, dynamic>> adminRequest(String method, String path, [Object? body]) async {
  http.Response response = await _send(method, adminApi.resolve(path), body, 'Bearer ${await adminToken()}');
  if (response.statusCode == 401) {
    response = await _send(method, adminApi.resolve(path), body, 'Bearer ${await adminToken(refresh: true)}');
  }
  return _json(response, '$method $path');
}

/// Returns a cached Admin API token, or logs in and approves the login on the Demo Device.
Future<String> adminToken({bool refresh = false}) async {
  final File cache = File('${stateDirectory.path}/admin-token.json');
  if (!refresh && cache.existsSync()) {
    final Map<String, dynamic> cached = jsonDecode(cache.readAsStringSync());
    final String? token = cached['token'] as String?;
    if (token != null && DateTime.parse(cached['expiresAt'] as String).isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return token;
    }
  }
  final Map<String, dynamic> login = _json(
    await _send('POST', adminApi.resolve('/api/v1/admin/auth/login'), {'username': adminUsername}),
    'admin login',
  );
  if (login['status'] != 'pending') {
    throw LabException('admin login: expected a pending attempt, got ${login['status']}');
  }
  final Future<http.Response> wait = _send('POST', adminApi.resolve('/api/v1/admin/auth/passwordless-wait'), {
    'authAttemptId': login['authAttemptId'],
    'challengeCode': login['challengeCode'],
    'waiterSecret': login['waiterSecret'],
  });
  await approveOnDemoDevice(login['authAttemptId'] as int, login['challengeCode'] as int);
  final http.Response response = await wait;
  final Map<String, dynamic> result = _json(response, 'admin passwordless-wait');
  if (result['success'] != true) {
    throw LabException('admin login was not approved (${result['status']})');
  }
  // An instance served to browsers (ezkey.online) leaves the token out of the answer and sets it as the session
  // cookie. It is the same token, and the Admin API takes it as a bearer in both cases.
  final String? token = result['token'] as String? ?? RegExp('EZKEY_ADMIN_SESSION=([^;,]+)').firstMatch(response.headers['set-cookie'] ?? '')?.group(1);
  if (token == null) {
    throw const LabException('admin login: approved, but the answer holds no token and no session cookie');
  }
  writeSecret(cache, jsonEncode({'token': token, 'expiresAt': result['expiresAt']}));
  return token;
}

/// Approves [authAttemptId] on the administrator's Demo Device enrollment, through its web forms: the
/// sign-in [code] pulls the attempt, then goes with the approval.
Future<void> approveOnDemoDevice(int authAttemptId, int code) async {
  final String home = (await _demoDeviceGet('/phone/ezkey')).body;
  final RegExpMatch? card = RegExp('data-enrollment-id="(\\d+)">(?:(?!</a>)[\\s\\S])*?<span>${RegExp.escape(adminEnrollmentName)}</span>').firstMatch(home);
  if (card == null) {
    throw LabException('no "$adminEnrollmentName" enrollment on the Demo Device ($demoDevice/phone/ezkey)');
  }
  final String authPath = '/phone/ezkey/enrollments/${card.group(1)}/auth';
  // The attempt exists since the login answered, so one pull is enough. It claims it: the page holds it only once.
  final String page = (await _demoDevicePost('$authPath/pull', {'code': '$code'})).body;
  final String? attemptId = RegExp(r'name="authAttemptId" value="(\d+)"').firstMatch(page)?.group(1);
  final String? proofToken = RegExp(r'name="authAttemptProofToken" value="([^"]+)"').firstMatch(page)?.group(1);
  if (attemptId != '$authAttemptId' || proofToken == null) {
    throw LabException('the Demo Device did not find auth attempt $authAttemptId with its code');
  }
  final http.Response response = await _demoDevicePost('$authPath/respond', {
    'authAttemptId': '$authAttemptId',
    'authAttemptProofToken': proofToken,
    'challengeResponse': '$code',
    'approved': 'true',
  });
  if (!response.body.contains('demo-device-result-success')) {
    throw LabException('the Demo Device did not confirm the approval (HTTP ${response.statusCode})');
  }
}

/// Returns the integration API `Authorization` header for [integrationId], creating an API key when needed.
Future<String> integrationAuthorization(int integrationId, {bool refresh = false}) async {
  final File cache = File('${stateDirectory.path}/api-key-$integrationId.json');
  if (refresh || !cache.existsSync()) {
    final Map<String, dynamic> key = await adminRequest('POST', '/api/v1/api-keys', {'integrationId': integrationId, 'description': 'scripts/ezkey_lab.dart'});
    writeSecret(cache, jsonEncode({'integrationKey': key['integrationKey'], 'secretKey': key['secretKey']}));
  }
  final Map<String, dynamic> key = jsonDecode(cache.readAsStringSync());
  return 'Basic ${base64.encode(utf8.encode('${key['integrationKey']}:${key['secretKey']}'))}';
}

/// Writes a secret to [cache], in a folder only this user can open.
void writeSecret(File cache, String content) {
  stateDirectory.createSync(recursive: true);
  if (!Platform.isWindows) {
    final ProcessResult result = Process.runSync('chmod', ['700', stateDirectory.path]);
    if (result.exitCode != 0) {
      throw LabException('could not protect ${stateDirectory.path}');
    }
  }
  cache.writeAsStringSync(content);
}

/// A lab step that failed. Messages never contain tokens or secrets.
class LabException implements Exception {
  /// Creates a new lab exception.
  const LabException(this.message);

  /// What went wrong.
  final String message;
}

final http.Client _client = http.Client();

/// The Demo Device session cookie (it keeps the claimed attempt in the HTTP session).
String? _demoDeviceCookie;

Future<http.Response> _demoDeviceGet(String path) async => _keepCookie(await _client.get(demoDevice.resolve(path), headers: {'Cookie': _demoDeviceCookie ?? ''}));

Future<http.Response> _demoDevicePost(String path, Map<String, String> form) async =>
    _keepCookie(await _client.post(demoDevice.resolve(path), headers: {'Cookie': _demoDeviceCookie ?? ''}, body: form));

/// Remembers the session cookie of a Demo Device [response].
http.Response _keepCookie(http.Response response) {
  final String? setCookie = response.headers['set-cookie'];
  if (setCookie != null) {
    _demoDeviceCookie = setCookie.split(';').first;
  }
  return response;
}

Future<http.Response> _send(String method, Uri uri, Object? body, [String? authorization]) async {
  final http.Request request = http.Request(method, uri)..headers['Accept'] = 'application/json';
  if (authorization != null) {
    request.headers['Authorization'] = authorization;
  }
  if (body != null) {
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(body);
  }
  try {
    return await http.Response.fromStream(await _client.send(request).timeout(const Duration(seconds: 120)));
  } on Exception catch (ex) {
    throw LabException('$method $uri failed: ${ex.runtimeType} (is the stack up?)');
  }
}

Map<String, dynamic> _json(http.Response response, String what) {
  if (response.statusCode < 200 || response.statusCode >= 300) {
    Object? type;
    try {
      type = (jsonDecode(response.body) as Map)['type'];
    } on Object catch (_) {}
    throw LabException('$what: HTTP ${response.statusCode}${type == null ? '' : ' ($type)'}');
  }
  return response.body.isEmpty ? {} : jsonDecode(response.body) as Map<String, dynamic>;
}
