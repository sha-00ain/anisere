import React, { useState } from 'react';
import {
  ArrowLeft,
  Download,
  ExternalLink,
  HardDriveDownload,
  Pause,
  Play,
  RotateCcw,
  Trash2,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { OfflineStore, triggerDeviceSave } from '../services/offlineStore';
import { formatBytes, formatSpeed } from '../utils/format';
import type { DownloadPriority, DownloadTask } from '../types/models';
import { NetworkPoster } from './NetworkPoster';

interface DownloadsScreenProps {
  initialTab?: number;
  onBack: () => void;
}

export function DownloadsScreen({ initialTab = 0, onBack }: DownloadsScreenProps) {
  const {
    downloads,
    maxConcurrentDownloads,
    setMaxConcurrentDownloads,
    pauseDownload,
    resumeDownload,
    cancelDownload,
    removeDownload,
    setDownloadPriority,
    retryAllFailedDownloads,
    clearDownloadHistory,
    playOfflineDownload,
    showToast,
  } = useApp();

  const [tab, setTab] = useState(Math.min(2, Math.max(0, initialTab)));

  const queueTasks = downloads.filter(
    (t) => t.status === 'pending' || t.status === 'downloading' || t.status === 'paused'
  );
  const offlineTasks = downloads.filter((t) => t.status === 'completed');
  const historyTasks = downloads.filter(
    (t) => t.status === 'completed' || t.status === 'failed' || t.status === 'cancelled'
  );

  const activeList = tab === 0 ? queueTasks : tab === 1 ? offlineTasks : historyTasks;
  const totalBytes = downloads.reduce((acc, t) => acc + t.downloadedBytes, 0);

  const saveToDevice = async (task: DownloadTask) => {
    const rec = await OfflineStore.get(task.id);
    if (rec) {
      triggerDeviceSave(rec.blob, rec.fileName);
      showToast(`Saving ${rec.fileName} to device...`);
    } else {
      showToast('Offline copy not found.');
    }
  };

  return (
    <div className="min-h-full bg-[#090B10] pb-12">
      <header className="border-b border-[#2A3342]/70 px-4 pt-4 sm:px-6">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={onBack}
              aria-label="Back"
              className="flex h-9 w-9 items-center justify-center rounded-lg hover:bg-[#1C2330]"
            >
              <ArrowLeft className="h-5 w-5" />
            </button>
            <h1 className="text-xl font-extrabold tracking-tight text-[#F4F5F7]">Downloads</h1>
          </div>
          <div className="flex items-center gap-2 text-xs">
            <label className="flex items-center gap-2 text-[#9AA4B2]">
              Concurrency
              <select
                value={maxConcurrentDownloads}
                onChange={(e) => setMaxConcurrentDownloads(Number(e.target.value))}
                className="rounded-lg border border-[#2A3342] bg-[#141821] px-2 py-1 text-[#F4F5F7]"
              >
                {[1, 2, 3, 4].map((n) => (
                  <option key={n} value={n}>
                    {n}
                  </option>
                ))}
              </select>
            </label>
            <button
              type="button"
              onClick={retryAllFailedDownloads}
              className="rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 py-1.5 font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              Retry failed
            </button>
            <button
              type="button"
              onClick={clearDownloadHistory}
              className="rounded-lg border border-[#2A3342] bg-[#141821] px-2.5 py-1.5 font-semibold text-[#F4F5F7] hover:bg-[#1C2330]"
            >
              Clear history
            </button>
          </div>
        </div>

        <div className="mt-3 flex gap-6">
          {[
            `Queue (${queueTasks.length})`,
            `Offline (${offlineTasks.length})`,
            `History (${historyTasks.length})`,
          ].map((label, idx) => (
            <button
              key={label}
              type="button"
              onClick={() => setTab(idx)}
              className={`whitespace-nowrap border-b-2 pb-3 text-sm font-semibold tabular-nums transition-colors ${
                tab === idx
                  ? 'border-[#E5484D] text-[#F4F5F7]'
                  : 'border-transparent text-[#9AA4B2] hover:text-[#F4F5F7]'
              }`}
            >
              {label}
            </button>
          ))}
        </div>
      </header>

      <div className="border-b border-[#2A3342]/60 bg-[#141821] px-4 py-2 text-xs text-[#9AA4B2] tabular-nums sm:px-6">
        {formatBytes(totalBytes)} downloaded · {offlineTasks.length} offline file(s) ready to play
      </div>

      <div className="mx-auto max-w-4xl px-4 py-5 sm:px-6">
        {activeList.length === 0 ? (
          <div className="flex flex-col items-center justify-center py-20 text-center">
            <Download className="h-11 w-11 text-[#9AA4B2]" />
            <h2 className="mt-3 text-base font-bold text-[#F4F5F7]">
              {tab === 0
                ? 'No active or queued downloads'
                : tab === 1
                  ? 'Offline library is empty'
                  : 'No download history yet'}
            </h2>
            <p className="mt-1.5 max-w-sm text-sm text-[#9AA4B2]">
              Tap Download in the player to save videos in the background for offline viewing and
              your device gallery.
            </p>
          </div>
        ) : (
          <div className="space-y-3">
            {activeList.map((task) => (
              <TaskCard
                key={task.id}
                task={task}
                onPause={() => pauseDownload(task.id)}
                onResume={() => resumeDownload(task.id)}
                onCancel={() => cancelDownload(task.id)}
                onRemove={() => removeDownload(task.id)}
                onPriority={(p) => setDownloadPriority(task.id, p)}
                onPlayOffline={() => void playOfflineDownload(task)}
                onSaveDevice={() => void saveToDevice(task)}
              />
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function TaskCard({
  task,
  onPause,
  onResume,
  onCancel,
  onRemove,
  onPriority,
  onPlayOffline,
  onSaveDevice,
}: {
  task: DownloadTask;
  onPause: () => void;
  onResume: () => void;
  onCancel: () => void;
  onRemove: () => void;
  onPriority: (p: DownloadPriority) => void;
  onPlayOffline: () => void;
  onSaveDevice: () => void;
}) {
  const pct = task.totalBytes > 0 ? Math.round((task.downloadedBytes / task.totalBytes) * 100) : 0;
  return (
    <div className="flex flex-wrap items-start gap-3 rounded-xl border border-[#2A3342] bg-[#141821] p-3">
      <div className="h-20 w-14 shrink-0 overflow-hidden rounded-lg bg-[#090B10]">
        <NetworkPoster url={task.posterUrl} alt={task.title} />
      </div>
      <div className="min-w-0 flex-1">
        <div className="truncate text-sm font-bold text-[#F4F5F7]">{task.title}</div>
        <div className="mt-1 text-xs text-[#9AA4B2] tabular-nums">
          {task.status === 'downloading'
            ? `${formatBytes(task.downloadedBytes)}${task.totalBytes > 0 ? ` / ${formatBytes(task.totalBytes)} (${pct}%)` : ''} · ${formatSpeed(task.speedBytesPerSec)}`
            : task.status === 'completed'
              ? `Offline ready · ${formatBytes(task.downloadedBytes)}`
              : `${task.status.toUpperCase()}${task.error ? ` · ${task.error}` : ''}`}
          {task.quality ? ` · ${task.quality}` : ''}
        </div>
        {(task.status === 'downloading' ||
          task.status === 'paused' ||
          task.status === 'pending') && (
          <div className="mt-2 h-1.5 w-full overflow-hidden rounded-full bg-white/10">
            <div
              className={`h-full rounded-full transition-all ${
                task.status === 'paused' ? 'bg-amber-400' : 'bg-[#E5484D]'
              }`}
              style={{ width: `${Math.max(task.status === 'downloading' ? 5 : 2, pct)}%` }}
            />
          </div>
        )}
        <div className="mt-1.5 truncate text-[11px] text-[#9AA4B2]">{task.fileName}</div>
      </div>
      <div className="flex shrink-0 flex-wrap items-center gap-1.5">
        {task.status === 'completed' ? (
          <>
            <button
              type="button"
              onClick={onPlayOffline}
              className="inline-flex items-center gap-1.5 rounded-lg bg-[#E5484D] px-3 py-1.5 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              <Play className="h-3.5 w-3.5 fill-current" />
              Play Offline
            </button>
            <button
              type="button"
              title="Save to device gallery / downloads"
              onClick={onSaveDevice}
              className="rounded-lg border border-[#2A3342] bg-[#1C2330] p-1.5 text-[#FFB547] hover:border-[#FFB547]"
            >
              <HardDriveDownload className="h-4 w-4" />
            </button>
          </>
        ) : (
          <>
            <select
              aria-label="Priority"
              value={task.priority}
              onChange={(e) => onPriority(e.target.value as DownloadPriority)}
              className="rounded-lg border border-[#2A3342] bg-[#1C2330] px-1.5 py-1 text-[11px] text-[#F4F5F7]"
            >
              <option value="high">High</option>
              <option value="normal">Normal</option>
              <option value="low">Low</option>
            </select>
            {task.status === 'pending' || task.status === 'downloading' ? (
              <button
                type="button"
                title="Pause"
                onClick={onPause}
                className="rounded-lg p-1.5 text-[#F4F5F7] hover:bg-[#1C2330]"
              >
                <Pause className="h-4 w-4" />
              </button>
            ) : (
              <button
                type="button"
                title="Retry / Resume"
                onClick={onResume}
                className="rounded-lg p-1.5 text-[#F4F5F7] hover:bg-[#1C2330]"
              >
                {task.status === 'failed' ? (
                  <RotateCcw className="h-4 w-4" />
                ) : (
                  <Play className="h-4 w-4" />
                )}
              </button>
            )}
            {(task.status === 'pending' ||
              task.status === 'downloading' ||
              task.status === 'paused') && (
              <button
                type="button"
                onClick={onCancel}
                className="rounded-lg px-2 py-1 text-[11px] text-[#9AA4B2] hover:bg-[#1C2330]"
              >
                Cancel
              </button>
            )}
          </>
        )}
        <a
          href={task.url}
          target="_blank"
          rel="noopener noreferrer"
          title="Open source URL"
          className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
        >
          <ExternalLink className="h-4 w-4" />
        </a>
        <button
          type="button"
          title="Remove"
          onClick={onRemove}
          className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#E5484D]"
        >
          <Trash2 className="h-4 w-4" />
        </button>
      </div>
    </div>
  );
}
