import 'dart:convert';
import 'dart:io';

class ParkingLotRecord {
  const ParkingLotRecord(this.value);

  final Map<String, dynamic> value;

  String get id => value['id'] as String;

  bool get gameDay => value['gameDay'] as bool? ?? false;

  List<String> get permitTypes =>
      (value['permitTypes'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList();
}

class LotStore {
  LotStore(Iterable<Map<String, dynamic>> lots)
    : _lots = lots.map(ParkingLotRecord.new).toList(growable: false);

  factory LotStore.fromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! List) {
      throw const FormatException('Parking data must be a JSON array.');
    }
    return LotStore(
      decoded.map((item) {
        if (item is! Map) {
          throw const FormatException(
            'Each parking lot must be a JSON object.',
          );
        }
        return Map<String, dynamic>.from(item);
      }),
    );
  }

  final List<ParkingLotRecord> _lots;

  List<Map<String, dynamic>> find({bool? gameDay, String? permitType}) {
    final normalizedPermit = permitType?.trim().toLowerCase();
    return _lots
        .where((lot) {
          final matchesGameDay = gameDay == null || lot.gameDay == gameDay;
          final matchesPermit =
              normalizedPermit == null ||
              normalizedPermit.isEmpty ||
              lot.permitTypes.any(
                (permit) => permit.toLowerCase() == normalizedPermit,
              );
          return matchesGameDay && matchesPermit;
        })
        .map((lot) => lot.value)
        .toList(growable: false);
  }

  Map<String, dynamic>? findById(String id) {
    for (final lot in _lots) {
      if (lot.id == id) return lot.value;
    }
    return null;
  }
}

class ParkingServer {
  ParkingServer(this.store, {this.reportFile})
    : _reports = reportFile != null && reportFile.existsSync()
          ? (jsonDecode(reportFile.readAsStringSync()) as List<dynamic>)
                .cast<Map<String, dynamic>>()
          : [];

  final LotStore store;
  final File? reportFile;
  List<Map<String, dynamic>> _reports;

  bool _recent(Map<String, dynamic> report, DateTime now) =>
      DateTime.parse(report['reportedAt'] as String)
          .isAfter(now.subtract(const Duration(minutes: 5)));

  Future<void> _availability(HttpRequest request) async {
    final now = DateTime.now().toUtc();
    if (request.method == 'POST') {
      final bytes = <int>[];
      await for (final chunk in request) {
        if (bytes.length + chunk.length > 4096) {
          await _writeJson(request, 413, {'error': 'Report is too large'});
          return;
        }
        bytes.addAll(chunk);
      }
      Object? body;
      try {
        body = jsonDecode(utf8.decode(bytes));
      } on FormatException {
        body = null;
      }
      final rawTip = body is Map<String, dynamic> ? body['tip'] : null;
      final tip = rawTip is String ? rawTip.trim() : '';
      if (body is! Map<String, dynamic> ||
          (rawTip != null && rawTip is! String) ||
          tip.runes.length > 160 ||
          body['lotId'] is! String ||
          store.findById(body['lotId'] as String) == null ||
          body['reporter'] is! String ||
          !RegExp(r'^[a-f0-9]{32}$').hasMatch(body['reporter'] as String) ||
          !const {
            'available',
            'filling-up',
            'very-busy',
            'full',
          }.contains(body['status'])) {
        await _writeJson(request, 400, {'error': 'Invalid parking report'});
        return;
      }
      final next = [
        for (final report in _reports)
          if (_recent(report, now) &&
              (report['lotId'] != body['lotId'] ||
                  report['reporter'] != body['reporter']))
            report,
        {
          'lotId': body['lotId'],
          'reporter': body['reporter'],
          'status': body['status'],
          'reportedAt': now.toIso8601String(),
          if (tip.isNotEmpty) 'tip': tip,
        },
      ];
      try {
        final file = reportFile;
        if (file != null) {
          File('${file.path}.tmp')
            ..writeAsStringSync(jsonEncode(next), flush: true)
            ..renameSync(file.path);
        }
        _reports = next;
      } on FileSystemException {
        await _writeJson(request, 503, {'error': 'Could not store report'});
        return;
      }
    } else if (request.method != 'GET') {
      await _writeJson(request, 405, {'error': 'Method not allowed'});
      return;
    }
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final report in _reports.where((report) => _recent(report, now))) {
      (groups[report['lotId'] as String] ??= []).add(report);
    }
    final summaries = <Map<String, dynamic>>[];
    for (final entry in groups.entries) {
      final votes = <String, int>{};
      for (final report in entry.value) {
        final status = report['status'] as String;
        votes.update(status, (count) => count + 1, ifAbsent: () => 1);
      }
      final winner = votes.keys
          .where((status) => votes[status]! * 2 > entry.value.length)
          .firstOrNull;
      summaries.add({
        'lotId': entry.key,
        'status': winner ?? 'unknown',
        'reportedAt': entry.value.last['reportedAt'],
        'tip': entry.value.reversed
            .map((report) => report['tip'])
            .whereType<String>()
            .firstOrNull,
      });
    }
    request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    await _writeJson(request, 200, {'reports': summaries});
  }

  Future<void> serve({String host = '0.0.0.0', int port = 8080}) async {
    final server = await HttpServer.bind(host, port);
    stdout.writeln('GeauxPark API listening on http://$host:$port');
    await for (final request in server) {
      await _handle(request);
    }
  }

  Future<void> _handle(HttpRequest request) async {
    _addCorsHeaders(request.response);
    if (request.method == 'OPTIONS') {
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
      return;
    }

    if (request.uri.path == '/availability') {
      await _availability(request);
      return;
    }
    if (request.method != 'GET') {
      await _writeJson(request, 405, {'error': 'Method not allowed'});
      return;
    }

    final segments = request.uri.pathSegments;
    if (segments.length == 1 && segments.first == 'health') {
      await _writeJson(request, 200, {'status': 'ok'});
      return;
    }

    if (segments.length == 1 && segments.first == 'lots') {
      final gameDayValue = request.uri.queryParameters['gameDay'];
      final gameDay = gameDayValue == null
          ? null
          : switch (gameDayValue.toLowerCase()) {
              'true' => true,
              'false' => false,
              _ => null,
            };
      if (gameDayValue != null && gameDay == null) {
        await _writeJson(request, 400, {
          'error': 'gameDay must be true or false',
        });
        return;
      }
      final lots = store.find(
        gameDay: gameDay,
        permitType: request.uri.queryParameters['permitType'],
      );
      await _writeJson(request, 200, {'lots': lots});
      return;
    }

    if (segments.length == 2 &&
        (segments.first == 'lots' || segments.first == 'parking-lots')) {
      final lot = store.findById(segments[1]);
      await _writeJson(
        request,
        lot == null ? 404 : 200,
        lot ?? {'error': 'Parking lot not found'},
      );
      return;
    }

    await _writeJson(request, 404, {'error': 'Route not found'});
  }

  Future<void> _writeJson(
    HttpRequest request,
    int status,
    Map<String, dynamic> body,
  ) async {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    await request.response.close();
  }

  void _addCorsHeaders(HttpResponse response) {
    response.headers
      ..set(HttpHeaders.accessControlAllowOriginHeader, '*')
      ..set(HttpHeaders.accessControlAllowMethodsHeader, 'GET, POST, OPTIONS')
      ..set(HttpHeaders.accessControlAllowHeadersHeader, 'Content-Type');
  }
}
