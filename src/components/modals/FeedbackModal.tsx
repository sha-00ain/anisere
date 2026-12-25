import React, { useState } from 'react';
import { CheckCircle2, Loader2, MessageSquarePlus, Send, X } from 'lucide-react';
import { AETHRYON_BRAND } from '../../services/ausLinks';

interface FeedbackModalProps {
  appVersion: string;
  onClose: () => void;
}

const CATEGORIES = [
  { id: 'general', label: 'General' },
  { id: 'bug', label: 'Bug' },
  { id: 'idea', label: 'Idea' },
  { id: 'praise', label: 'Praise' },
  { id: 'other', label: 'Other' },
] as const;

type FeedbackCategory = (typeof CATEGORIES)[number]['id'];

export function FeedbackModal({ appVersion, onClose }: FeedbackModalProps) {
  const [category, setCategory] = useState<FeedbackCategory>('general');
  const [message, setMessage] = useState('');
  const [contact, setContact] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = message.trim();
    if (trimmed.length < 3 || trimmed.length > 2000) {
      setError('Please write between 3 and 2000 characters.');
      return;
    }

    setSubmitting(true);
    setError(null);
    try {
      const res = await fetch(AETHRYON_BRAND.feedbackEndpoint, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'omit',
        referrerPolicy: 'no-referrer',
        body: JSON.stringify({
          source: AETHRYON_BRAND.appSourceId,
          message: trimmed,
          category,
          contact: contact.trim() || undefined,
          appVersion,
          platform: 'web',
          website: '',
        }),
      });

      if (res.status === 202 || res.ok) {
        setMessage('');
        setContact('');
        setSent(true);
        return;
      }
      if (res.status === 429) {
        setError('Too many messages sent (max 5 per minute). Please wait a moment and try again.');
        return;
      }
      setError('Could not send feedback right now. Please try again.');
    } catch {
      setError('Network error — your message is kept below. Please try again.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 p-4 backdrop-blur-xs"
      onClick={onClose}
      role="dialog"
      aria-modal="true"
      aria-labelledby="feedback-modal-title"
    >
      <div
        className="w-full max-w-lg rounded-2xl border border-[#2A3342] bg-[#141821] p-6 shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        <div className="flex items-start justify-between gap-4">
          <div className="flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-[#FFB547]/15 text-[#FFB547]">
              <MessageSquarePlus className="h-5 w-5" />
            </div>
            <div>
              <h2 id="feedback-modal-title" className="text-base font-bold text-[#F4F5F7]">
                Send Feedback
              </h2>
              <p className="text-xs text-[#9AA4B2]">
                Share bugs, ideas, or thoughts with {AETHRYON_BRAND.companyName}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            aria-label="Close"
            className="rounded-lg p-1.5 text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        {sent ? (
          <div className="py-8 text-center">
            <CheckCircle2 className="mx-auto h-12 w-12 text-emerald-400" />
            <h3 className="mt-3 text-lg font-bold text-[#F4F5F7]">Thank you!</h3>
            <p className="mt-1.5 text-sm text-[#9AA4B2]">
              Your feedback has been received. We appreciate you taking the time to help improve the
              app.
            </p>
            <button
              type="button"
              onClick={onClose}
              className="mt-5 rounded-xl bg-[#E5484D] px-6 py-2.5 text-xs font-bold text-white hover:bg-[#d63e43]"
            >
              Done
            </button>
          </div>
        ) : (
          <form onSubmit={handleSubmit} className="mt-5 space-y-4">
            <div>
              <span className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]">Category</span>
              <div className="flex flex-wrap gap-2">
                {CATEGORIES.map((c) => (
                  <button
                    key={c.id}
                    type="button"
                    onClick={() => setCategory(c.id)}
                    className={`rounded-xl border px-3 py-1.5 text-xs font-semibold transition-colors ${
                      category === c.id
                        ? 'border-[#FFB547] bg-[#FFB547]/15 text-[#FFB547]'
                        : 'border-[#2A3342] bg-[#090B10] text-[#9AA4B2] hover:text-[#F4F5F7]'
                    }`}
                  >
                    {c.label}
                  </button>
                ))}
              </div>
            </div>

            <div>
              <div className="mb-1.5 flex items-center justify-between text-xs">
                <label htmlFor="feedback-message" className="font-semibold text-[#9AA4B2]">
                  Message
                </label>
                <span className="text-[#9AA4B2] tabular-nums">{message.trim().length} / 2000</span>
              </div>
              <textarea
                id="feedback-message"
                rows={4}
                maxLength={2000}
                value={message}
                onChange={(e) => {
                  setMessage(e.target.value);
                  if (error) setError(null);
                }}
                placeholder="Write your feedback (3–2000 characters)..."
                className="w-full resize-none rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
              />
            </div>

            <div>
              <label
                htmlFor="feedback-contact"
                className="mb-1.5 block text-xs font-semibold text-[#9AA4B2]"
              >
                Contact (optional)
              </label>
              <input
                id="feedback-contact"
                type="text"
                maxLength={160}
                value={contact}
                onChange={(e) => setContact(e.target.value)}
                placeholder="Email or handle if you'd like a reply"
                className="w-full rounded-xl border border-[#2A3342] bg-[#090B10] px-3.5 py-2.5 text-sm text-[#F4F5F7] placeholder-[#9AA4B2]/50 focus:border-[#E5484D] focus:outline-none"
              />
            </div>

            {error && (
              <p className="rounded-xl border border-[#E5484D]/35 bg-[#E5484D]/10 px-3 py-2 text-xs text-[#F4F5F7]">
                {error}
              </p>
            )}

            <div className="flex items-center justify-end gap-2 pt-2">
              <button
                type="button"
                onClick={onClose}
                className="rounded-xl border border-[#2A3342] px-4 py-2 text-xs font-semibold text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]"
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={submitting}
                className="inline-flex items-center gap-1.5 rounded-xl bg-[#E5484D] px-4 py-2 text-xs font-bold text-white hover:bg-[#d63e43] disabled:opacity-60"
              >
                {submitting ? (
                  <Loader2 className="h-3.5 w-3.5 animate-spin" />
                ) : (
                  <Send className="h-3.5 w-3.5" />
                )}
                {error ? 'Retry' : 'Send'}
              </button>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
