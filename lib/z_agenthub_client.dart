import 'dart:convert';

import 'lingofuse.dart';

/// Connection options for [Client].
class ClientOptions {
  static const String defaultEndpoint = 'ipc:z_agenthub';
  static const String defaultAppName = 'ZAgentHub';
  static const int defaultTimeoutMs = 10000;

  final String endpoint;
  final String appName;
  final int timeoutMs;
  final String token;

  const ClientOptions({
    this.endpoint = defaultEndpoint,
    this.appName = defaultAppName,
    this.timeoutMs = defaultTimeoutMs,
    this.token = '',
  });

  ClientOptions normalized() {
    final normalizedEndpoint = endpoint.trim();
    final normalizedAppName = appName.trim();
    return ClientOptions(
      endpoint: normalizedEndpoint.isEmpty ? defaultEndpoint : normalizedEndpoint,
      appName: normalizedAppName.isEmpty ? defaultAppName : normalizedAppName,
      timeoutMs: timeoutMs <= 0 ? defaultTimeoutMs : timeoutMs,
      token: token.trim(),
    );
  }
}

/// Error raised for transport, protocol, or Hub API failures.
class APIError implements Exception {
  final String api;
  final String code;
  final int status;
  final String message;
  final Map<String, dynamic>? payload;

  const APIError({
    this.api = '',
    required this.code,
    this.status = 0,
    required this.message,
    this.payload,
  });

  @override
  String toString() => message;
}

/// Transport abstraction, injectable for tests.
abstract class Transport {
  Map<String, dynamic> call(
    String apiName,
    Map<String, dynamic> payload,
    int timeoutMs,
  );

  void close();
}

/// Default transport backed by the bundled LingoFuse Dart binding.
class LingoFuseTransport implements Transport {
  final ClientOptions options;
  bool _closed = false;

  LingoFuseTransport(this.options) {
    try {
      Framework.resetPrepare();
      Framework.setOptQuiet(true);
      Framework.setOptConsoleOutput(false);
      Framework.setOptWaitConnectionReadyOk(true);
      Framework.setOptOverlapConnection(true);
      Framework.setOptWaitConnectionTimeout(options.timeoutMs);
      Framework.prepareClient(options.endpoint);
      Framework.prepareDone();
    } catch (error) {
      throw APIError(
        api: 'transport',
        code: 'CONNECT_FAILED',
        message: "prepareClient failed for '${options.endpoint}': $error",
      );
    }
  }

  @override
  Map<String, dynamic> call(
    String apiName,
    Map<String, dynamic> payload,
    int timeoutMs,
  ) {
    if (_closed) {
      throw APIError(
        api: apiName,
        code: 'TRANSPORT_CLOSED',
        message: 'transport is closed',
      );
    }
    DataHandle? param;
    DataHandle? response;
    try {
      param = DataHandle(apiName);
      LfIo.writeString(param, jsonEncode(payload));
      param.position = 0;
      response = Framework.call(options.appName, param, timeoutMs: timeoutMs);
      if (response.size == 0) {
        throw APIError(
          api: apiName,
          code: 'TIMEOUT',
          message: '$apiName timed out after $timeoutMs ms',
        );
      }
      response.position = 0;
      final text = LfIo.readString(response);
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw APIError(
          api: apiName,
          code: 'INVALID_RESPONSE',
          message: 'response is not a JSON object',
        );
      }
      return Map<String, dynamic>.from(decoded);
    } on APIError {
      rethrow;
    } catch (error) {
      throw APIError(
        api: apiName,
        code: 'TRANSPORT_ERROR',
        message: '$error',
      );
    } finally {
      response?.dispose();
      param?.dispose();
    }
  }

  @override
  void close() {
    if (_closed) return;
    _closed = true;
    Framework.exitMainThread();
    Framework.shutdown();
  }
}

class Session {
  final String id;
  final String title;
  final String agent;
  final String createdAt;
  final String updatedAt;

  const Session({
    required this.id,
    this.title = '',
    this.agent = '',
    this.createdAt = '',
    this.updatedAt = '',
  });

  factory Session.fromMap(Map<String, dynamic> map) {
    return Session(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      agent: map['agent'] as String? ?? '',
      createdAt: map['created_at'] as String? ?? '',
      updatedAt: map['updated_at'] as String? ?? '',
    );
  }
}

class SessionList {
  final List<Session> sessions;
  final int count;

  const SessionList({required this.sessions, required this.count});
}

class AgentTask {
  final String id;
  final String status;
  final String answer;
  final Map<String, dynamic> result;

  const AgentTask({
    required this.id,
    required this.status,
    required this.answer,
    required this.result,
  });
}

class ChatOptions {
  final String sessionId;
  final String agent;
  final bool? wait;

  const ChatOptions({this.sessionId = '', this.agent = '', this.wait});
}

class ChatResult {
  final String sessionId;
  final String taskId;
  final AgentTask task;
  final String answer;

  const ChatResult({
    required this.sessionId,
    required this.taskId,
    required this.task,
    required this.answer,
  });
}

class Client {
  final ClientOptions options;
  final Transport _transport;
  bool _closed = false;

  Client(Transport transport, {ClientOptions options = const ClientOptions()})
      : _transport = transport,
        options = options.normalized();

  factory Client.connect([ClientOptions options = const ClientOptions()]) {
    final normalized = options.normalized();
    return Client(LingoFuseTransport(normalized), options: normalized);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _transport.close();
  }

  Map<String, dynamic> _withAuth(Map<String, dynamic> payload) {
    if (options.token.isEmpty || payload.containsKey('token')) return payload;
    return {...payload, 'token': options.token};
  }

  Map<String, dynamic> callRaw(
    String apiName, [
    Map<String, dynamic> payload = const {},
  ]) {
    try {
      return _transport.call(apiName, _withAuth(payload), options.timeoutMs);
    } on APIError {
      rethrow;
    } catch (error) {
      throw APIError(api: apiName, code: 'TRANSPORT_ERROR', message: '$error');
    }
  }

  Map<String, dynamic> _requestData(
    String apiName, [
    Map<String, dynamic> payload = const {},
  ]) {
    final raw = callRaw(apiName, payload);
    if (raw['ok'] is bool && raw['ok'] == false) {
      throw APIError(
        api: apiName,
        code: 'API_ERROR',
        status: _asInt(raw['status']),
        message: raw['error'] as String? ?? '$apiName failed',
        payload: raw,
      );
    }
    final data = raw['data'];
    if (data == null) return <String, dynamic>{};
    if (data is! Map) {
      throw APIError(
        api: apiName,
        code: 'INVALID_RESPONSE',
        message: 'data field is not a JSON object',
        payload: raw,
      );
    }
    return Map<String, dynamic>.from(data);
  }

  Map<String, dynamic> serviceInfo() {
    final raw = callRaw('service_info');
    if (raw['ok'] is bool && raw['ok'] == false) {
      throw APIError(
        api: 'service_info',
        code: 'API_ERROR',
        status: _asInt(raw['status']),
        message: raw['error'] as String? ?? 'service_info failed',
        payload: raw,
      );
    }
    return raw;
  }

  Map<String, dynamic> health() => _requestData('health');
  Map<String, dynamic> manifest() => _requestData('manifest');
  Map<String, dynamic> tools() => _requestData('tools');

  Session createSession(String title, {String agent = 'default'}) {
    final trimmed = agent.trim();
    final data = _requestData('create_session', {
      'title': title,
      'agent': trimmed.isEmpty ? 'default' : trimmed,
    });
    final raw = data['session'];
    if (raw is! Map) {
      throw const APIError(
        api: 'create_session',
        code: 'INVALID_RESPONSE',
        message: 'response contains no session',
      );
    }
    final session = Session.fromMap(Map<String, dynamic>.from(raw));
    if (session.id.isEmpty) {
      throw const APIError(
        api: 'create_session',
        code: 'INVALID_RESPONSE',
        message: 'session id is empty',
      );
    }
    return session;
  }

  SessionList listSessions({int limit = 0}) {
    final payload = <String, dynamic>{};
    if (limit > 0) payload['limit'] = limit;
    final data = _requestData('list_sessions', payload);
    final rawSessions = data['sessions'];
    final sessions = <Session>[];
    if (rawSessions is List) {
      for (final item in rawSessions) {
        if (item is Map) {
          final session = Session.fromMap(Map<String, dynamic>.from(item));
          if (session.id.isNotEmpty) sessions.add(session);
        }
      }
    }
    var count = _asInt(data['count']);
    if (count == 0 && sessions.isNotEmpty) count = sessions.length;
    return SessionList(sessions: sessions, count: count);
  }

  Session getSession(String sessionId) {
    final data = _requestData('get_session', {'session_id': sessionId});
    final raw = data['session'];
    if (raw is! Map) {
      throw const APIError(
        api: 'get_session',
        code: 'INVALID_RESPONSE',
        message: 'response contains no session',
      );
    }
    final session = Session.fromMap(Map<String, dynamic>.from(raw));
    if (session.id.isEmpty) {
      throw const APIError(
        api: 'get_session',
        code: 'INVALID_RESPONSE',
        message: 'session id is empty',
      );
    }
    return session;
  }

  void deleteSession(String sessionId) {
    _requestData('delete_session', {'session_id': sessionId});
  }

  ChatResult chat(String message, [ChatOptions chatOptions = const ChatOptions()]) {
    final payload = <String, dynamic>{
      'message': message,
      'wait': chatOptions.wait ?? true,
    };
    if (chatOptions.sessionId.trim().isNotEmpty) {
      payload['session_id'] = chatOptions.sessionId;
    }
    if (chatOptions.agent.trim().isNotEmpty) {
      payload['agent'] = chatOptions.agent;
    }
    final data = _requestData('chat', payload);
    var task = const AgentTask(id: '', status: '', answer: '', result: {});
    final rawTask = data['task'];
    if (rawTask is Map) {
      final rawResult = rawTask['result'];
      final result = rawResult is Map
          ? Map<String, dynamic>.from(rawResult)
          : <String, dynamic>{};
      final topAnswer = rawTask['answer'] as String? ?? '';
      final answer = result['answer'] as String? ?? topAnswer;
      task = AgentTask(
        id: rawTask['id'] as String? ?? '',
        status: rawTask['status'] as String? ?? '',
        answer: topAnswer.isEmpty ? answer : topAnswer,
        result: result,
      );
    }
    var taskId = data['task_id'] as String? ?? '';
    if (taskId.isEmpty) taskId = task.id;
    if (taskId.isEmpty) {
      throw const APIError(
        api: 'chat',
        code: 'INVALID_RESPONSE',
        message: 'chat returned no task id',
      );
    }
    if (task.id.isEmpty) {
      task = AgentTask(
        id: taskId,
        status: task.status,
        answer: task.answer,
        result: task.result,
      );
    }
    final answer = task.result['answer'] as String? ?? task.answer;
    return ChatResult(
      sessionId: data['session_id'] as String? ?? '',
      taskId: taskId,
      task: task,
      answer: answer,
    );
  }
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return 0;
}