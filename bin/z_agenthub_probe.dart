import 'dart:convert';
import 'dart:io';

import 'package:lingofuse_dart_agent/z_agenthub.dart';

class _ProbeOptions {
  String endpoint =
      Platform.environment['Z_AGENTHUB_ENDPOINT'] ?? ClientOptions.defaultEndpoint;
  String appName =
      Platform.environment['Z_AGENTHUB_APP'] ?? ClientOptions.defaultAppName;
  String token = Platform.environment['Z_AGENTHUB_TOKEN'] ?? '';
  int timeoutMs = 10000;
  String sessionId = Platform.environment['Z_AGENTHUB_SESSION'] ?? '';
  String title = 'dart-agent probe';
  bool keepSession = false;
  bool deleteSession = false;
  String chat = '';
  bool help = false;
}

void _usage() {
  stderr.writeln('Usage: dart run bin/z_agenthub_probe.dart [--endpoint ADDR] '
      '[--app APP] [--token TOKEN] [--timeout MS] [--session ID] '
      '[--title TEXT] [--keep-session] [--delete-session] [--chat MESSAGE]');
}

_ProbeOptions _parseArgs(List<String> args) {
  final opts = _ProbeOptions();
  var index = 0;
  String needValue(String flag) {
    index += 1;
    if (index >= args.length) {
      throw APIError(code: 'BAD_ARGS', message: 'missing value for $flag');
    }
    return args[index];
  }

  while (index < args.length) {
    final arg = args[index];
    switch (arg) {
      case '--endpoint':
        opts.endpoint = needValue(arg);
      case '--app':
        opts.appName = needValue(arg);
      case '--token':
        opts.token = needValue(arg);
      case '--timeout':
        final value = int.tryParse(needValue(arg));
        if (value == null || value <= 0) {
          throw APIError(code: 'BAD_ARGS', message: 'invalid timeout');
        }
        opts.timeoutMs = value;
      case '--session':
        opts.sessionId = needValue(arg);
      case '--title':
        opts.title = needValue(arg);
      case '--chat':
        opts.chat = needValue(arg);
      case '--keep-session':
        opts.keepSession = true;
      case '--delete-session':
        opts.deleteSession = true;
      case '--help':
      case '-h':
        opts.help = true;
      default:
        throw APIError(code: 'BAD_ARGS', message: 'unexpected argument: $arg');
    }
    index += 1;
  }
  return opts;
}

int _sliceLength(Object? value) => value is List ? value.length : 0;

Map<String, dynamic> _run(_ProbeOptions opts) {
  if (opts.timeoutMs <= 0) opts.timeoutMs = 10000;
  final clientOptions = ClientOptions(
    endpoint: opts.endpoint,
    appName: opts.appName,
    timeoutMs: opts.timeoutMs,
    token: opts.token,
  ).normalized();
  final client = Client.connect(clientOptions);
  try {
    final info = client.serviceInfo();
    final health = client.health();
    final manifest = client.manifest();
    final tools = client.tools();

    var createdHere = false;
    var sessionId = opts.sessionId.trim();
    if (sessionId.isEmpty) {
      final created = client.createSession(opts.title);
      sessionId = created.id;
      createdHere = true;
    }
    final session = client.getSession(sessionId);
    final listed = client.listSessions(limit: 100);
    final listContains = listed.sessions.any((item) => item.id == sessionId);

    final result = <String, dynamic>{
      'language': 'dart',
      'client': 'LingoFuse-dartAgent',
      'endpoint': clientOptions.endpoint,
      'app': clientOptions.appName,
      'service': info['name'] ?? '',
      'version': info['version'] ?? '',
      'app_name': info['app_name'] ?? '',
      'apis_count': _sliceLength(info['apis']),
      'health_ok': health['ok'] == true,
      'manifest_kind': manifest['kind'] ?? '',
      'tools_count': _sliceLength(tools['tools']),
      'session_id': session.id,
      'session_title': session.title,
      'session_ok': session.id == sessionId,
      'list_count': listed.count,
      'list_contains_session': listContains,
      'roundtrip': true,
    };

    if (opts.chat.trim().isNotEmpty) {
      try {
        final chat = client.chat(opts.chat, ChatOptions(sessionId: sessionId));
        result['chat_ok'] = true;
        result['chat_task_id'] = chat.taskId;
        result['chat_answer'] = chat.answer;
      } catch (error) {
        result['chat_ok'] = false;
        result['chat_error'] = '$error';
      }
    }

    if ((createdHere && !opts.keepSession) || opts.deleteSession) {
      client.deleteSession(sessionId);
      result['session_deleted'] = true;
    }
    return result;
  } finally {
    client.close();
  }
}

void main(List<String> args) {
  try {
    final opts = _parseArgs(args);
    if (opts.help) {
      _usage();
      return;
    }
    final result = _run(opts);
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(result));
  } catch (error) {
    stderr.writeln('[dart-agent probe] ERROR: $error');
    exit(1);
  }
}