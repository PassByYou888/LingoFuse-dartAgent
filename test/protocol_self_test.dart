import 'dart:io';

import 'package:lingofuse_dart_agent/z_agenthub.dart';

class _FakeTransport implements Transport {
  final List<Map<String, dynamic>> responses = [];
  final List<Map<String, dynamic>> calls = [];
  Object? error;
  bool closed = false;

  @override
  Map<String, dynamic> call(
    String apiName,
    Map<String, dynamic> payload,
    int timeoutMs,
  ) {
    calls.add({'api': apiName, 'payload': {...payload}, 'timeoutMs': timeoutMs});
    if (error != null) throw error!;
    if (responses.isEmpty) return {'ok': false, 'error': 'no fake response'};
    return responses.removeAt(0);
  }

  @override
  void close() => closed = true;
}

int _passed = 0;
int _failed = 0;

void _check(String name, bool condition, [String detail = '']) {
  if (condition) {
    _passed += 1;
    stdout.writeln('PASS  $name');
  } else {
    _failed += 1;
    stdout.writeln('FAIL  $name${detail.isEmpty ? '' : ': $detail'}');
  }
}

Client _makeClient(_FakeTransport fake, {String token = ''}) => Client(
      fake,
      options: ClientOptions(
        endpoint: ' ipc:test ',
        timeoutMs: 0,
        token: token,
      ),
    );

void main() {
  // 01 options normalize
  final normalized = const ClientOptions(
    endpoint: '  ',
    appName: ' ',
    timeoutMs: -5,
    token: ' t ',
  ).normalized();
  _check(
    '01 options normalize',
    normalized.endpoint == ClientOptions.defaultEndpoint &&
        normalized.appName == ClientOptions.defaultAppName &&
        normalized.timeoutMs == ClientOptions.defaultTimeoutMs &&
        normalized.token == 't',
  );

  // 02 service_info + auth token injection
  final fake2 = _FakeTransport()
    ..responses.add({
      'ok': true,
      'name': 'z-agenthub',
      'version': '3.0',
      'apis': ['health', 'chat'],
    });
  final client2 = _makeClient(fake2, token: 'secret');
  final info = client2.serviceInfo();
  _check(
    '02 service_info + token injection',
    info['name'] == 'z-agenthub' &&
        fake2.calls.first['api'] == 'service_info' &&
        (fake2.calls.first['payload'] as Map)['token'] == 'secret' &&
        fake2.calls.first['timeoutMs'] == ClientOptions.defaultTimeoutMs,
  );

  // 03 request data unwrap
  final fake3 = _FakeTransport()
    ..responses.add({
      'ok': true,
      'data': {'ok': true, 'uptime': 12},
    });
  final health = _makeClient(fake3).health();
  _check(
    '03 request data unwrap',
    health['ok'] == true && health['uptime'] == 12,
  );

  // 04 API error
  final fake4 = _FakeTransport()
    ..responses.add({'ok': false, 'status': 404, 'error': 'session not found'});
  var apiErrorOk = false;
  try {
    _makeClient(fake4).getSession('missing');
  } on APIError catch (error) {
    apiErrorOk = error.api == 'get_session' &&
        error.status == 404 &&
        error.message == 'session not found';
  }
  _check('04 API error mapping', apiErrorOk);

  // 05 session CRUD
  final session = {
    'id': 'sess_1',
    'title': 'T',
    'agent': 'default',
    'created_at': '2026-01-01T00:00:00Z',
    'updated_at': '2026-01-01T00:00:00Z',
  };
  final fake5 = _FakeTransport()
    ..responses.addAll([
      {'ok': true, 'data': {'session': session}},
      {'ok': true, 'data': {'session': session}},
      {'ok': true, 'data': {'sessions': [session], 'count': 1}},
      {'ok': true, 'data': {'deleted': true}},
    ]);
  final client5 = _makeClient(fake5);
  final created = client5.createSession('T');
  final fetched = client5.getSession('sess_1');
  final listed = client5.listSessions(limit: 100);
  client5.deleteSession('sess_1');
  _check(
    '05 session CRUD',
    created.id == 'sess_1' &&
        fetched.title == 'T' &&
        listed.count == 1 &&
        listed.sessions.first.id == 'sess_1' &&
        (fake5.calls[2]['payload'] as Map)['limit'] == 100 &&
        fake5.calls[3]['api'] == 'delete_session',
  );

  // 06 chat normalizes answer
  final fake6 = _FakeTransport()
    ..responses.add({
      'ok': true,
      'data': {
        'session_id': 'sess_1',
        'task_id': 'task_1',
        'task': {
          'id': 'task_1',
          'status': 'completed',
          'answer': 'fallback',
          'result': {'answer': 'hello from hub'},
        },
      },
    });
  final client6 = _makeClient(fake6);
  final chat = client6.chat(
    'hello',
    const ChatOptions(sessionId: 'sess_1', agent: 'default'),
  );
  _check(
    '06 chat normalizes answer',
    chat.sessionId == 'sess_1' &&
        chat.taskId == 'task_1' &&
        chat.answer == 'hello from hub' &&
        chat.task.status == 'completed' &&
        (fake6.calls.first['payload'] as Map)['wait'] == true,
  );

  // 07 missing task id
  final fake7 = _FakeTransport()
    ..responses.add({
      'ok': true,
      'data': {'session_id': 'sess_1'},
    });
  var missingTaskOk = false;
  try {
    _makeClient(fake7).chat('hello');
  } on APIError catch (error) {
    missingTaskOk = error.code == 'INVALID_RESPONSE';
  }
  _check('07 chat rejects missing task id', missingTaskOk);

  // 08 transport error wrapped
  final fake8 = _FakeTransport()
    ..error = const APIError(api: 'health', code: 'TIMEOUT', message: 'timed out');
  var timeoutOk = false;
  try {
    _makeClient(fake8).health();
  } on APIError catch (error) {
    timeoutOk = error.code == 'TIMEOUT';
  }
  _check('08 transport error preserved', timeoutOk);

  // 09 close idempotent
  final fake9 = _FakeTransport();
  final client9 = _makeClient(fake9);
  client9.close();
  client9.close();
  _check('09 close idempotent', fake9.closed);

  stdout.writeln('');
  stdout.writeln('passed=$_passed failed=$_failed');
  if (_failed > 0) exit(1);
}