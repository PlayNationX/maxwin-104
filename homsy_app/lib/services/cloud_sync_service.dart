import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/company_settings.dart';
import 'storage_service.dart';

enum CloudSyncState {
  synced,
  syncing,
  offline,
}

class CloudSyncService extends ChangeNotifier {
  static final CloudSyncService _instance = CloudSyncService._internal();
  factory CloudSyncService() => _instance;
  CloudSyncService._internal();

  CloudSyncState _state = CloudSyncState.synced;
  CloudSyncState get state => _state;

  DateTime? _lastSyncTime;
  DateTime? get lastSyncTime => _lastSyncTime;

  String _cloudRoomCode = 'MAXWIN-104';
  String get cloudRoomCode => _cloudRoomCode;
  String get cloudSyncCode => _cloudRoomCode;

  String _customCloudEndpoint = defaultLiveFirebaseEndpoint;
  String get customCloudEndpoint => _customCloudEndpoint;

  // Dynamic connected staff count based on active accommodation members
  int connectedStaffCount = 0;

  Timer? _autoSyncTimer;
  Timer? _debounceTimer;
  bool _isSyncingInProgress = false;
  bool _syncPending = false;
  bool _syncPendingPushFirst = false;
  bool _hasUnpushedLocalChanges = false;
  bool _isPullMerging = false;
  bool _isInitialized = false;
  bool _hasCompletedInitialPull = false;
  String? _lastRemoteTimestamp;

  /// Initializes live background cloud sync, listening to local storage changes
  /// and polling only a 25-byte timestamp check every 5 seconds so Firebase free
  /// quota is preserved while edits sync rapidly across devices.
  void init(StorageService storage) {
    if (_isInitialized) return;
    _isInitialized = true;
    connectedStaffCount = storage.getMembers().length;

    final settings = storage.getSettings();
    if (settings.cloudSyncEndpoint.isNotEmpty) {
      _customCloudEndpoint = settings.cloudSyncEndpoint;
    } else {
      _customCloudEndpoint = defaultLiveFirebaseEndpoint;
    }
    if (settings.cloudAccommodationCode.isNotEmpty) {
      _cloudRoomCode = settings.cloudAccommodationCode;
    }

    // Auto-sync whenever local storage changes (debounced by 120ms)
    storage.addListener(() {
      _onStorageChanged(storage);
    });

    // Lightweight 25-byte timestamp poll every 5 seconds
    startAutoSync(storage, interval: const Duration(seconds: 5));

    // CRITICAL: Perform initial sync PULL FIRST so existing cloud data is never overwritten!
    syncNow(storage, pushFirst: false);
  }

  void _onStorageChanged(StorageService storage) {
    connectedStaffCount = storage.getMembers().length;
    if (_isPullMerging) return; // Ignore notifications triggered by incoming cloud merges
    _hasUnpushedLocalChanges = true;
    if (!_hasCompletedInitialPull) return; // NEVER push before completing the initial cloud pull!
    _syncPending = true;
    _syncPendingPushFirst = true;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 120), () {
      syncNow(storage, pushFirst: true);
    });
  }

  void configure({String? roomCode, String? endpoint}) {
    if (roomCode != null && roomCode.isNotEmpty) _cloudRoomCode = roomCode.trim().toUpperCase();
    if (endpoint != null && endpoint.trim().isNotEmpty) {
      _customCloudEndpoint = endpoint.trim();
      _lastRemoteTimestamp = null;
    }
    notifyListeners();
  }

  void startAutoSync(StorageService storage, {Duration interval = const Duration(seconds: 5)}) {
    _autoSyncTimer?.cancel();
    _autoSyncTimer = Timer.periodic(interval, (_) {
      syncNow(storage);
    });
  }

  void stopAutoSync() {
    _autoSyncTimer?.cancel();
    _debounceTimer?.cancel();
  }

  String _normalizeEndpoint(String raw) {
    var ep = raw.trim();
    if (ep.isEmpty) ep = defaultLiveFirebaseEndpoint;

    final isFirebase = ep.contains('firebaseio.com') || ep.contains('firebasedatabase.app');
    if (isFirebase && !ep.endsWith('.json')) {
      while (ep.endsWith('/')) {
        ep = ep.substring(0, ep.length - 1);
      }
      ep = '$ep/maxwin104.json';
    }
    return ep;
  }

  String _firebaseBasePath(String normalizedEndpoint) {
    if (normalizedEndpoint.endsWith('.json')) {
      return normalizedEndpoint.substring(0, normalizedEndpoint.length - 5);
    }
    return normalizedEndpoint;
  }

  Future<String?> _fetchRemoteTimestamp(http.Client client, String basePath) async {
    try {
      final tsUri = Uri.parse('$basePath/timestamp.json');
      final res = await client.get(tsUri, headers: {
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 8));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is String && decoded.isNotEmpty) {
          return decoded;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _downloadMissingImages(
    http.Client client,
    String basePath,
    StorageService storage,
  ) async {
    final pending = storage.getPendingCloudImageDownloads();
    if (pending.isEmpty) return;

    const batchSize = 4;
    for (int i = 0; i < pending.length; i += batchSize) {
      final batch = pending.skip(i).take(batchSize).toList();
      await Future.wait(batch.map((entry) async {
        try {
          final imgUri = Uri.parse('${basePath}_images/${entry.key}.json');
          final res = await client.get(imgUri).timeout(const Duration(seconds: 20));
          if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty && res.body != 'null') {
            final parsed = jsonDecode(res.body);
            if (parsed is Map && parsed['data'] is String) {
              final dataUri = parsed['data'] as String;
              final hash = (parsed['hash'] as String?) ?? entry.hash;
              _isPullMerging = true;
              try {
                await storage.applyDownloadedCloudImage(entry.key, hash, dataUri);
              } finally {
                _isPullMerging = false;
              }
            }
          }
        } catch (e) {
          debugPrint('Image fetch warning (${entry.key}): $e');
        }
      }));
    }
  }

  Future<bool> _pullAndMerge(
    http.Client client,
    Uri uri,
    bool isFirebase,
    String basePath,
    StorageService storage,
  ) async {
    try {
      final res = await client.get(uri, headers: {
        'Accept': 'application/json',
        'x-sync-code': _cloudRoomCode,
      }).timeout(const Duration(seconds: 45));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final remoteBody = res.body;
        if (remoteBody.isNotEmpty && remoteBody != 'null') {
          try {
            final decoded = jsonDecode(remoteBody);
            if (decoded is Map && decoded['timestamp'] is String) {
              _lastRemoteTimestamp = decoded['timestamp'] as String;
            }
          } catch (_) {}

          _isPullMerging = true;
          try {
            await storage.mergeAccommodationJson(remoteBody);
          } finally {
            _isPullMerging = false;
          }

          if (isFirebase) {
            await _downloadMissingImages(client, basePath, storage);
          }
        }
        return true;
      }
      debugPrint('Cloud sync pull HTTP ${res.statusCode}');
      return false;
    } catch (e) {
      debugPrint('Cloud sync pull warning: $e');
      return false;
    }
  }

  Future<bool> _pushState(
    http.Client client,
    Uri uri,
    bool isFirebase,
    String basePath,
    StorageService storage,
  ) async {
    try {
      // Compress oversized >90KB images once locally without re-triggering sync loop
      _isPullMerging = true;
      try {
        await storage.optimizeOversizedCatalogueImages();
      } finally {
        _isPullMerging = false;
      }

      final pushTs = DateTime.now().toIso8601String();
      final Map<String, Map<String, String>> externalImages = {};

      final exportJson = storage.exportAccommodationJson(
        overrideTimestamp: pushTs,
        externalizeImages: isFirebase,
        outExternalImages: isFirebase ? externalImages : null,
      );

      if (isFirebase && externalImages.isNotEmpty) {
        final uploadedHashes = storage.getUploadedImageHashes();
        final toUpload = <MapEntry<String, Map<String, String>>>[];
        for (final entry in externalImages.entries) {
          if (uploadedHashes[entry.key] != entry.value['hash']) {
            toUpload.add(entry);
          }
        }

        const batchSize = 4;
        for (int i = 0; i < toUpload.length; i += batchSize) {
          final batch = toUpload.skip(i).take(batchSize).toList();
          await Future.wait(batch.map((entry) async {
            try {
              final imgUri = Uri.parse('${basePath}_images/${entry.key}.json');
              final imgRes = await client
                  .put(
                    imgUri,
                    headers: {'Content-Type': 'application/json; charset=utf-8'},
                    body: jsonEncode(entry.value),
                  )
                  .timeout(const Duration(seconds: 25));
              if (imgRes.statusCode >= 200 && imgRes.statusCode < 300) {
                uploadedHashes[entry.key] = entry.value['hash']!;
              }
            } catch (e) {
              debugPrint('Image push error (${entry.key}): $e');
            }
          }));
        }
        await storage.saveUploadedImageHashes(uploadedHashes);
      }

      final headers = {
        'Content-Type': 'application/json; charset=utf-8',
        'x-sync-code': _cloudRoomCode,
      };
      final res = isFirebase
          ? await client.put(uri, headers: headers, body: exportJson).timeout(const Duration(seconds: 30))
          : await client.post(uri, headers: headers, body: exportJson).timeout(const Duration(seconds: 45));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        _lastRemoteTimestamp = pushTs;
        debugPrint('Cloud sync push succeeded: ${res.statusCode} (${exportJson.length} bytes)');
        return true;
      } else {
        debugPrint('Cloud sync push failed with ${res.statusCode}: ${res.body}');
        return false;
      }
    } catch (e) {
      debugPrint('Cloud sync push error: $e');
      return false;
    }
  }

  /// Performs live multi-device bidirectional cloud synchronization
  Future<bool> syncNow(StorageService storage, {bool pushFirst = false}) async {
    if (_isSyncingInProgress) {
      if (pushFirst) {
        _syncPendingPushFirst = true;
        _hasUnpushedLocalChanges = true;
      }
      _syncPending = true;
      return true;
    }
    _isSyncingInProgress = true;
    final wasManualOrPush = pushFirst || _hasUnpushedLocalChanges || !_hasCompletedInitialPull;
    if (wasManualOrPush) {
      _state = CloudSyncState.syncing;
      notifyListeners();
    }

    bool overallOk = false;
    try {
      final now = DateTime.now();
      final settings = storage.getSettings();
      String effectiveEndpoint = _customCloudEndpoint.isNotEmpty
          ? _customCloudEndpoint
          : (settings.cloudSyncEndpoint.isNotEmpty ? settings.cloudSyncEndpoint : defaultLiveFirebaseEndpoint);

      effectiveEndpoint = _normalizeEndpoint(effectiveEndpoint);

      final isFirebase = effectiveEndpoint.contains('firebaseio.com') ||
          effectiveEndpoint.contains('firebasedatabase.app');
      final basePath = _firebaseBasePath(effectiveEndpoint);

      final uri = Uri.parse(effectiveEndpoint);
      final client = http.Client();

      try {
        if (!_hasCompletedInitialPull) {
          // 1. Must pull initial remote state cleanly before pushing anything
          final pullOk = await _pullAndMerge(client, uri, isFirebase, basePath, storage);
          if (pullOk) {
            _hasCompletedInitialPull = true;
            if (_hasUnpushedLocalChanges || pushFirst) {
              final pushOk = await _pushState(client, uri, isFirebase, basePath, storage);
              if (pushOk) {
                _hasUnpushedLocalChanges = false;
              }
              overallOk = pushOk;
            } else {
              overallOk = true;
            }
          } else {
            overallOk = false;
          }
        } else if (pushFirst || _hasUnpushedLocalChanges) {
          // 2. Local device has changes: if remote changed since last pull, merge remote first so nothing is overwritten!
          if (isFirebase && _lastRemoteTimestamp != null) {
            final remoteTs = await _fetchRemoteTimestamp(client, basePath);
            if (remoteTs != null && remoteTs != _lastRemoteTimestamp) {
              await _pullAndMerge(client, uri, isFirebase, basePath, storage);
            }
          }
          final pushOk = await _pushState(client, uri, isFirebase, basePath, storage);
          if (pushOk) {
            _hasUnpushedLocalChanges = false;
          }
          overallOk = pushOk;
        } else {
          // 3. Routine background poll: check 25-byte timestamp first!
          bool needFullPull = true;
          if (isFirebase && _lastRemoteTimestamp != null) {
            final remoteTs = await _fetchRemoteTimestamp(client, basePath);
            if (remoteTs != null && remoteTs == _lastRemoteTimestamp) {
              needFullPull = false;
              overallOk = true;
            }
          }
          if (needFullPull) {
            overallOk = await _pullAndMerge(client, uri, isFirebase, basePath, storage);
          } else if (isFirebase) {
            // Even if core timestamp unchanged, finish any pending image downloads
            await _downloadMissingImages(client, basePath, storage);
          }
        }
      } finally {
        client.close();
      }

      if (overallOk) {
        _lastSyncTime = now;
        _state = CloudSyncState.synced;

        final currentSettings = storage.getSettings();
        final timeStr = '${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
        if (currentSettings.lastSyncedTime != timeStr ||
            currentSettings.cloudSyncEndpoint != effectiveEndpoint) {
          final updated = currentSettings.copyWith(
            cloudSyncEndpoint: effectiveEndpoint,
            cloudAccommodationCode: _cloudRoomCode,
            cloudSyncStatus: 'Live Synchronized (Code: $_cloudRoomCode)',
            lastSyncedTime: timeStr,
          );
          await storage.saveSettingsSilently(updated);
        }
      } else {
        _state = CloudSyncState.offline;
      }

      notifyListeners();
      return overallOk;
    } catch (e) {
      debugPrint('Cloud sync general error: $e');
      _state = CloudSyncState.offline;
      notifyListeners();
      return false;
    } finally {
      _isSyncingInProgress = false;
      if (_syncPending) {
        final doPushFirst = _syncPendingPushFirst;
        _syncPending = false;
        _syncPendingPushFirst = false;
        Future.microtask(() => syncNow(storage, pushFirst: doPushFirst));
      }
    }
  }
}
