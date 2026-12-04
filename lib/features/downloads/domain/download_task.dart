enum DownloadStatus {
  pending,
  downloading,
  paused,
  completed,
  failed,
  cancelled,
}

enum DownloadPriority {
  low(-1, 'Low'),
  normal(0, 'Normal'),
  high(1, 'High');

  const DownloadPriority(this.weight, this.label);
  final int weight;
  final String label;
}

enum DownloadSourceType { http, bdix, torrent }

/// A subtitle file associated with a [DownloadTask].
class DownloadedSubtitle {
  const DownloadedSubtitle({
    required this.url,
    required this.label,
    this.language,
    this.localPath,
  });

  final String url;
  final String label;
  final String? language;
  final String? localPath;

  DownloadedSubtitle copyWith({
    String? url,
    String? label,
    String? language,
    String? localPath,
  }) {
    return DownloadedSubtitle(
      url: url ?? this.url,
      label: label ?? this.label,
      language: language ?? this.language,
      localPath: localPath ?? this.localPath,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'url': url,
        'label': label,
        'language': language,
        'localPath': localPath,
      };

  factory DownloadedSubtitle.fromJson(Map<String, dynamic> json) {
    return DownloadedSubtitle(
      url: json['url'] as String? ?? '',
      label: json['label'] as String? ?? 'Subtitles',
      language: json['language'] as String?,
      localPath: json['localPath'] as String?,
    );
  }
}

/// Represents one media download task managed by the Download Manager.
class DownloadTask {
  const DownloadTask({
    required this.id,
    required this.url,
    required this.title,
    required this.fileName,
    required this.savePath,
    this.posterUrl,
    this.totalBytes = 0,
    this.downloadedBytes = 0,
    this.speedBytesPerSec = 0,
    this.status = DownloadStatus.pending,
    this.priority = DownloadPriority.normal,
    this.sourceType = DownloadSourceType.http,
    this.error,
    this.resumable = false,
    required this.createdAt,
    this.completedAt,
    this.headers = const <String, String>{},
    this.quality,
    this.format,
    this.mediaId,
    this.mediaType,
    this.seasonNumber,
    this.episodeNumber,
    this.eTag,
    this.lastModified,
    this.retryCount = 0,
    this.maxRetries = 3,
    this.subtitles = const <DownloadedSubtitle>[],
    this.torrentId,
    this.torrentFileIndex,
    this.integrityVerified = false,
    this.queueOrder = 0,
  });

  final String id;
  final String url;
  final String title;
  final String fileName;
  final String savePath;
  final String? posterUrl;
  final int totalBytes;
  final int downloadedBytes;
  final int speedBytesPerSec;
  final DownloadStatus status;
  final DownloadPriority priority;
  final DownloadSourceType sourceType;
  final String? error;
  final bool resumable;
  final DateTime createdAt;
  final DateTime? completedAt;
  final Map<String, String> headers;
  final String? quality;
  final String? format;
  final String? mediaId;
  final String? mediaType;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? eTag;
  final String? lastModified;
  final int retryCount;
  final int maxRetries;
  final List<DownloadedSubtitle> subtitles;
  final int? torrentId;
  final int? torrentFileIndex;
  final bool integrityVerified;
  final int queueOrder;

  bool get isPending => status == DownloadStatus.pending;
  bool get isDownloading => status == DownloadStatus.downloading;
  bool get isPaused => status == DownloadStatus.paused;
  bool get isCompleted => status == DownloadStatus.completed;
  bool get isFailed => status == DownloadStatus.failed;
  bool get isCancelled => status == DownloadStatus.cancelled;
  bool get isActive => isDownloading || isPending;

  double get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  int? get estimatedSecondsRemaining {
    if (speedBytesPerSec <= 0 || totalBytes <= 0 || downloadedBytes >= totalBytes) {
      return null;
    }
    return ((totalBytes - downloadedBytes) / speedBytesPerSec).round();
  }

  DownloadTask copyWith({
    String? id,
    String? url,
    String? title,
    String? fileName,
    String? savePath,
    String? posterUrl,
    int? totalBytes,
    int? downloadedBytes,
    int? speedBytesPerSec,
    DownloadStatus? status,
    DownloadPriority? priority,
    DownloadSourceType? sourceType,
    String? error,
    bool clearError = false,
    bool? resumable,
    DateTime? createdAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    Map<String, String>? headers,
    String? quality,
    String? format,
    String? mediaId,
    String? mediaType,
    int? seasonNumber,
    int? episodeNumber,
    String? eTag,
    String? lastModified,
    int? retryCount,
    int? maxRetries,
    List<DownloadedSubtitle>? subtitles,
    int? torrentId,
    int? torrentFileIndex,
    bool? integrityVerified,
    int? queueOrder,
  }) {
    return DownloadTask(
      id: id ?? this.id,
      url: url ?? this.url,
      title: title ?? this.title,
      fileName: fileName ?? this.fileName,
      savePath: savePath ?? this.savePath,
      posterUrl: posterUrl ?? this.posterUrl,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      speedBytesPerSec: speedBytesPerSec ?? this.speedBytesPerSec,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      sourceType: sourceType ?? this.sourceType,
      error: clearError ? null : (error ?? this.error),
      resumable: resumable ?? this.resumable,
      createdAt: createdAt ?? this.createdAt,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      headers: headers ?? this.headers,
      quality: quality ?? this.quality,
      format: format ?? this.format,
      mediaId: mediaId ?? this.mediaId,
      mediaType: mediaType ?? this.mediaType,
      seasonNumber: seasonNumber ?? this.seasonNumber,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      eTag: eTag ?? this.eTag,
      lastModified: lastModified ?? this.lastModified,
      retryCount: retryCount ?? this.retryCount,
      maxRetries: maxRetries ?? this.maxRetries,
      subtitles: subtitles ?? this.subtitles,
      torrentId: torrentId ?? this.torrentId,
      torrentFileIndex: torrentFileIndex ?? this.torrentFileIndex,
      integrityVerified: integrityVerified ?? this.integrityVerified,
      queueOrder: queueOrder ?? this.queueOrder,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'url': url,
        'title': title,
        'fileName': fileName,
        'savePath': savePath,
        'posterUrl': posterUrl,
        'totalBytes': totalBytes,
        'downloadedBytes': downloadedBytes,
        'status': status.name,
        'priority': priority.name,
        'sourceType': sourceType.name,
        'error': error,
        'resumable': resumable,
        'createdAt': createdAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'headers': headers,
        'quality': quality,
        'format': format,
        'mediaId': mediaId,
        'mediaType': mediaType,
        'seasonNumber': seasonNumber,
        'episodeNumber': episodeNumber,
        'eTag': eTag,
        'lastModified': lastModified,
        'retryCount': retryCount,
        'maxRetries': maxRetries,
        'subtitles': subtitles.map((DownloadedSubtitle s) => s.toJson()).toList(),
        'torrentId': torrentId,
        'torrentFileIndex': torrentFileIndex,
        'integrityVerified': integrityVerified,
        'queueOrder': queueOrder,
      };

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    final DownloadStatus parsedStatus = DownloadStatus.values.firstWhere(
      (DownloadStatus s) => s.name == json['status'],
      orElse: () => DownloadStatus.failed,
    );
    final DownloadPriority parsedPriority = DownloadPriority.values.firstWhere(
      (DownloadPriority p) => p.name == json['priority'],
      orElse: () => DownloadPriority.normal,
    );
    final DownloadSourceType parsedSourceType = DownloadSourceType.values.firstWhere(
      (DownloadSourceType t) => t.name == json['sourceType'],
      orElse: () => DownloadSourceType.http,
    );
    final List<DownloadedSubtitle> parsedSubtitles = (json['subtitles'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(DownloadedSubtitle.fromJson)
            .toList() ??
        const <DownloadedSubtitle>[];

    // If app terminated while downloading, restore as paused so user/queue can resume cleanly.
    final DownloadStatus restoredStatus =
        parsedStatus == DownloadStatus.downloading ? DownloadStatus.paused : parsedStatus;

    return DownloadTask(
      id: json['id'] as String,
      url: json['url'] as String,
      title: json['title'] as String? ?? 'Untitled',
      fileName: json['fileName'] as String? ?? 'media.mp4',
      savePath: json['savePath'] as String? ?? '',
      posterUrl: json['posterUrl'] as String?,
      totalBytes: json['totalBytes'] as int? ?? 0,
      downloadedBytes: json['downloadedBytes'] as int? ?? 0,
      status: restoredStatus,
      priority: parsedPriority,
      sourceType: parsedSourceType,
      error: json['error'] as String?,
      resumable: json['resumable'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      completedAt: json['completedAt'] != null
          ? DateTime.tryParse(json['completedAt'] as String)
          : null,
      headers: (json['headers'] as Map<String, dynamic>?)?.map(
            (String k, dynamic v) => MapEntry<String, String>(k, v.toString()),
          ) ??
          const <String, String>{},
      quality: json['quality'] as String?,
      format: json['format'] as String?,
      mediaId: json['mediaId'] as String?,
      mediaType: json['mediaType'] as String?,
      seasonNumber: json['seasonNumber'] as int?,
      episodeNumber: json['episodeNumber'] as int?,
      eTag: json['eTag'] as String?,
      lastModified: json['lastModified'] as String?,
      retryCount: json['retryCount'] as int? ?? 0,
      maxRetries: json['maxRetries'] as int? ?? 3,
      subtitles: parsedSubtitles,
      torrentId: json['torrentId'] as int?,
      torrentFileIndex: json['torrentFileIndex'] as int?,
      integrityVerified: json['integrityVerified'] as bool? ?? false,
      queueOrder: json['queueOrder'] as int? ?? 0,
    );
  }
}
