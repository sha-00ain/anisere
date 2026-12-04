enum TorrentFilePriority {
  skip('Skip'),
  low('Low'),
  normal('Normal'),
  high('High');

  const TorrentFilePriority(this.label);
  final String label;
}

/// State of one torrent, independent of the native engine.
class TorrentStatus {
  const TorrentStatus({
    required this.id,
    required this.name,
    this.stateLabel = 'Downloading',
    this.progress = 0,
    this.downloadRate = 0,
    this.uploadRate = 0,
    this.totalDone = 0,
    this.totalWanted = 0,
    this.peers = 0,
    this.seeds = 0,
    this.isPaused = false,
    this.isFinished = false,
    this.hasMetadata = false,
    this.error,
    this.savePath,
    this.infoHash,
  });

  final int id;
  final String name;
  final String stateLabel;

  /// 0 to 1.
  final double progress;
  final int downloadRate;
  final int uploadRate;
  final int totalDone;
  final int totalWanted;
  final int peers;
  final int seeds;
  final bool isPaused;
  final bool isFinished;

  /// True once the file list is known.
  final bool hasMetadata;
  final String? error;
  final String? savePath;
  final String? infoHash;

  TorrentStatus copyWith({
    String? name,
    String? stateLabel,
    double? progress,
    int? downloadRate,
    int? uploadRate,
    int? totalDone,
    int? totalWanted,
    int? peers,
    int? seeds,
    bool? isPaused,
    bool? isFinished,
    bool? hasMetadata,
    String? error,
    bool clearError = false,
    String? savePath,
    String? infoHash,
  }) {
    return TorrentStatus(
      id: id,
      name: name ?? this.name,
      stateLabel: stateLabel ?? this.stateLabel,
      progress: progress ?? this.progress,
      downloadRate: downloadRate ?? this.downloadRate,
      uploadRate: uploadRate ?? this.uploadRate,
      totalDone: totalDone ?? this.totalDone,
      totalWanted: totalWanted ?? this.totalWanted,
      peers: peers ?? this.peers,
      seeds: seeds ?? this.seeds,
      isPaused: isPaused ?? this.isPaused,
      isFinished: isFinished ?? this.isFinished,
      hasMetadata: hasMetadata ?? this.hasMetadata,
      error: clearError ? null : (error ?? this.error),
      savePath: savePath ?? this.savePath,
      infoHash: infoHash ?? this.infoHash,
    );
  }
}

class TorrentFileEntry {
  const TorrentFileEntry({
    required this.index,
    required this.name,
    required this.size,
    required this.isStreamable,
    this.priority = TorrentFilePriority.normal,
    this.downloadedBytes = 0,
    this.path,
  });

  final int index;
  final String name;
  final int size;

  /// True for files the engine can stream (video files).
  final bool isStreamable;
  final TorrentFilePriority priority;
  final int downloadedBytes;
  final String? path;

  bool get isSubtitle {
    final String lower = name.toLowerCase();
    return lower.endsWith('.srt') ||
        lower.endsWith('.vtt') ||
        lower.endsWith('.ass') ||
        lower.endsWith('.ssa');
  }

  double get progress => size > 0 ? (downloadedBytes / size).clamp(0.0, 1.0) : 0.0;
}

/// A running stream. [url] is a local `http://127.0.0.1:port/...` address for the player.
class TorrentStreamStatus {
  const TorrentStreamStatus({
    required this.streamId,
    required this.torrentId,
    required this.fileIndex,
    required this.url,
    this.isReady = false,
    this.bufferFraction = 0,
    this.downloadRate = 0,
    this.peers = 0,
    this.error,
  });

  final int streamId;
  final int torrentId;
  final int fileIndex;
  final String url;

  /// True when the player can connect.
  final bool isReady;

  /// 0 to 1.
  final double bufferFraction;
  final int downloadRate;
  final int peers;
  final String? error;
}
