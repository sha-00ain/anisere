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

  TorrentStatus copyWith({
    String? name,
    String? stateLabel,
    double? progress,
    int? downloadRate,
    int? peers,
    bool? isPaused,
    bool? hasMetadata,
    String? error,
  }) {
    return TorrentStatus(
      id: id,
      name: name ?? this.name,
      stateLabel: stateLabel ?? this.stateLabel,
      progress: progress ?? this.progress,
      downloadRate: downloadRate ?? this.downloadRate,
      uploadRate: uploadRate,
      totalDone: totalDone,
      totalWanted: totalWanted,
      peers: peers ?? this.peers,
      seeds: seeds,
      isPaused: isPaused ?? this.isPaused,
      isFinished: isFinished,
      hasMetadata: hasMetadata ?? this.hasMetadata,
      error: error ?? this.error,
    );
  }
}

class TorrentFileEntry {
  const TorrentFileEntry({
    required this.index,
    required this.name,
    required this.size,
    required this.isStreamable,
  });

  final int index;
  final String name;
  final int size;

  /// True for files the engine can stream (video files).
  final bool isStreamable;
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
}
