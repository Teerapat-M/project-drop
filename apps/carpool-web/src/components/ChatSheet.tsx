import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { demoMessagesFor, demoPreview } from '../fixtures';
import { carPhotoSrc } from '../lib/carIcons';
import {
  CHAT_IMAGE_ERR_RETRY,
  CHAT_IMAGE_ERR_SEND,
  CHAT_IMAGE_ERR_SIGN,
  CHAT_IMAGE_ERR_TYPE,
  CHAT_IMAGE_ERR_UPLOAD,
  isDirectImageSrc,
  resizeChatImage,
  signChatImageWithCache,
  thaiChatImageError,
  uploadChatImage,
  useChatImageUrl,
  validateChatImage,
} from '../lib/chatImage';
import { formatDepart } from '../lib/format';
import { getSupabase } from '../supabase';
import { useAuth } from '../auth/AuthProvider';
import type { ChatMessage, TripPreview } from '../types';

type Props = {
  open: boolean;
  tripId: string | null;
  onClose: () => void;
  onMinimize: () => void;
};

type MessageRow = {
  id: string;
  trip_id: string;
  sender_id: string;
  body: string | null;
  image_path?: string | null;
  created_at: string;
};

function toChatMessage(row: MessageRow, uid: string | undefined): ChatMessage {
  return {
    id: row.id,
    trip_id: row.trip_id,
    sender_id: row.sender_id,
    sender_name: row.sender_id === uid ? 'คุณ' : 'ผู้ร่วมทริป',
    body: row.body,
    image_path: row.image_path ?? null,
    created_at: row.created_at,
    mine: row.sender_id === uid,
  };
}

function ChatSignedImage({
  path,
  alt,
  demo,
  onOpen,
}: {
  path: string;
  alt: string;
  demo: boolean;
  onOpen: (path: string) => void;
}) {
  const { src, failed, retry } = useChatImageUrl(path, demo);

  if (failed) {
    return (
      <div className="chat-img-failed" data-testid="chat-img-failed">
        <p>{CHAT_IMAGE_ERR_SIGN}</p>
        <button className="nav-link tap-target" type="button" onClick={retry}>
          {CHAT_IMAGE_ERR_RETRY}
        </button>
      </div>
    );
  }
  if (!src) return null;
  return (
    <button
      type="button"
      className="chat-msg-thumb-btn"
      data-testid="chat-msg-thumb"
      aria-label="ดูรูปเต็ม"
      onClick={() => onOpen(path)}
    >
      <img src={src} alt={alt} className="chat-msg-thumb" />
    </button>
  );
}

export function ChatLightbox({
  path,
  demo,
  onClose,
}: {
  path: string;
  demo: boolean;
  onClose: () => void;
}) {
  const [src, setSrc] = useState<string | null>(null);
  const retried = useRef(false);

  useEffect(() => {
    retried.current = false;
    if (isDirectImageSrc(path, demo)) {
      setSrc(path);
      return;
    }
    let cancelled = false;
    const supabase = getSupabase();
    if (!supabase) {
      setSrc(null);
      return;
    }
    void signChatImageWithCache(supabase, path, { force: true }).then((url) => {
      if (!cancelled) setSrc(url);
    });
    return () => {
      cancelled = true;
    };
  }, [path, demo]);

  const onError = () => {
    if (retried.current || isDirectImageSrc(path, demo)) return;
    retried.current = true;
    const supabase = getSupabase();
    if (!supabase) return;
    void signChatImageWithCache(supabase, path, { force: true }).then((url) => {
      setSrc(url);
    });
  };

  return (
    <div
      className="chat-lightbox"
      data-testid="chat-lightbox"
      role="dialog"
      aria-modal="true"
      aria-label="รูปเต็ม"
      onClick={onClose}
    >
      <button className="chat-lightbox-close nav-link tap-target" type="button">
        ปิด
      </button>
      {src ? (
        <img
          src={src}
          alt="รูปเต็ม"
          data-testid="chat-lightbox-img"
          onError={onError}
          onClick={(e) => e.stopPropagation()}
        />
      ) : null}
    </div>
  );
}

export function ChatSheet({ open, tripId, onClose, onMinimize }: Props) {
  const { demo, user } = useAuth();
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [body, setBody] = useState('');
  const [busy, setBusy] = useState(false);
  const [sendError, setSendError] = useState<string | null>(null);
  const [livePreview, setLivePreview] = useState<TripPreview | null>(null);
  const [pendingFile, setPendingFile] = useState<File | null>(null);
  const [pendingUrl, setPendingUrl] = useState<string | null>(null);
  const [uploadPct, setUploadPct] = useState<number | null>(null);
  const [lightboxPath, setLightboxPath] = useState<string | null>(null);
  const fileRef = useRef<HTMLInputElement>(null);
  const preview = demo ? (tripId ? demoPreview(tripId) : null) : livePreview;

  useEffect(() => {
    if (!open || !tripId || demo) {
      if (demo && tripId) setLivePreview(null);
      return;
    }
    const supabase = getSupabase();
    if (!supabase) return;
    void supabase.rpc('carpool_trip_preview', { p_trip_id: tripId }).then(({ data }) => {
      setLivePreview((data as TripPreview) ?? null);
    });
  }, [demo, open, tripId]);

  useEffect(() => {
    if (!open || !tripId) return;
    if (demo) {
      setMessages(demoMessagesFor(tripId));
      return;
    }
    const supabase = getSupabase();
    if (!supabase) return;
    void supabase
      .from('carpool_messages')
      .select('id, trip_id, sender_id, body, image_path, created_at')
      .eq('trip_id', tripId)
      .order('created_at')
      .then(({ data }) => {
        const uid = user?.id;
        setMessages((data ?? []).map((row) => toChatMessage(row as MessageRow, uid)));
      });
    const channel = supabase
      .channel(`msgs:${tripId}`)
      .on(
        'postgres_changes',
        { event: 'INSERT', schema: 'public', table: 'carpool_messages', filter: `trip_id=eq.${tripId}` },
        (payload) => {
          const row = payload.new as MessageRow;
          const uid = user?.id;
          setMessages((prev) =>
            prev.some((m) => m.id === row.id) ? prev : [...prev, toChatMessage(row, uid)],
          );
        },
      )
      .subscribe();
    return () => {
      void supabase.removeChannel(channel);
    };
  }, [demo, open, tripId, user?.id]);

  useEffect(() => {
    return () => {
      if (pendingUrl) URL.revokeObjectURL(pendingUrl);
    };
  }, [pendingUrl]);

  useEffect(() => {
    if (!lightboxPath) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setLightboxPath(null);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [lightboxPath]);

  if (!open) return null;

  const clearPending = () => {
    if (pendingUrl) URL.revokeObjectURL(pendingUrl);
    setPendingFile(null);
    setPendingUrl(null);
  };

  const onPickFile = async (file: File | undefined) => {
    if (fileRef.current) fileRef.current.value = '';
    if (!file) return;
    setSendError(null);
    let check: Awaited<ReturnType<typeof validateChatImage>>;
    try {
      check = await validateChatImage(file);
    } catch {
      setSendError(CHAT_IMAGE_ERR_TYPE);
      return;
    }
    if (!check.ok) {
      setSendError(check.error);
      return;
    }
    if (pendingUrl) URL.revokeObjectURL(pendingUrl);
    let preview: string;
    try {
      preview = URL.createObjectURL(file);
    } catch {
      setSendError(CHAT_IMAGE_ERR_UPLOAD);
      return;
    }
    setPendingFile(file);
    setPendingUrl(preview);
  };

  const send = async () => {
    const text = body.trim();
    if ((!text && !pendingFile) || !tripId) return;
    setSendError(null);
    if (demo) {
      let imagePath: string | null = null;
      if (pendingFile) {
        try {
          const resized = await resizeChatImage(pendingFile, pendingFile.type);
          imagePath = URL.createObjectURL(resized.blob);
        } catch {
          setSendError(CHAT_IMAGE_ERR_UPLOAD);
          return;
        }
      }
      setMessages((prev) => [
        ...prev,
        {
          id: `local-${prev.length}`,
          trip_id: tripId,
          sender_id: 'you',
          sender_name: 'คุณ',
          body: text || null,
          image_path: imagePath,
          created_at: new Date().toISOString(),
          mine: true,
        },
      ]);
      setBody('');
      clearPending();
      return;
    }
    const supabase = getSupabase();
    const uid = user?.id;
    if (!supabase || !uid) return;
    setBusy(true);
    setUploadPct(pendingFile ? 0 : null);
    let imagePath: string | null = null;
    try {
      if (pendingFile) {
        setUploadPct(10);
        const resized = await resizeChatImage(pendingFile, pendingFile.type);
        setUploadPct(40);
        imagePath = await uploadChatImage(supabase, {
          tripId,
          blob: resized.blob,
          contentType: resized.mime,
          ext: resized.ext,
          onProgress: setUploadPct,
        });
      }
      const { error } = await supabase.from('carpool_messages').insert({
        trip_id: tripId,
        sender_id: uid,
        body: text || null,
        image_path: imagePath,
      });
      if (error) setSendError(CHAT_IMAGE_ERR_SEND);
      else {
        setBody('');
        clearPending();
      }
    } catch (err) {
      setSendError(thaiChatImageError(err));
    }
    setBusy(false);
    setUploadPct(null);
  };

  const canSend = Boolean(tripId) && !busy && Boolean(body.trim() || pendingFile);

  return (
    <div className="chat-sheet" data-testid="chat-sheet" role="dialog" aria-label="แชทกับเพื่อนร่วมทาง">
      <div className="chat-sheet-head">
        <button className="nav-link tap-target" type="button" onClick={onClose}>
          ปิด
        </button>
        <div className="chat-sheet-title">
          {preview ? (
            <img
              src={carPhotoSrc(preview)}
              alt=""
              className="car-photo car-photo-sm"
              data-testid="chat-car"
            />
          ) : null}
          <span>แชทกับเพื่อนร่วมทาง</span>
          {preview ? (
            <span className="muted">
              {preview.pickup_label} → {preview.dest_label} · {formatDepart(preview.depart_at)}
            </span>
          ) : null}
        </div>
        <button className="nav-link tap-target" type="button" onClick={onMinimize}>
          ย่อ
        </button>
      </div>
      <div className="chat-sheet-body" data-testid="chat-messages">
        {!tripId ? (
          <p className="muted" data-testid="chat-no-trip">
            เปิดแชทจากทริปที่คุณร่วม · <Link to="/my-trips">ทริปของคุณ</Link>
          </p>
        ) : messages.length === 0 ? (
          <p className="muted" data-testid="chat-empty">
            ยังไม่มีข้อความกับเพื่อนร่วมทาง
          </p>
        ) : (
          messages.map((m) => (
            <article
              key={m.id}
              className={`chat-msg ${m.mine ? 'mine' : 'theirs'}`}
              data-testid={`chat-msg-${m.id}`}
            >
              <p className="muted" style={{ margin: 0 }}>
                {m.sender_name} · {formatDepart(m.created_at)}
              </p>
              {m.image_path ? (
                <ChatSignedImage
                  path={m.image_path}
                  alt={m.body?.trim() ? m.body : 'รูปในแชท'}
                  demo={demo}
                  onOpen={setLightboxPath}
                />
              ) : null}
              {m.body?.trim() ? <p style={{ margin: '4px 0 0' }}>{m.body}</p> : null}
            </article>
          ))
        )}
      </div>
      {pendingUrl ? (
        <div className="chat-pending" data-testid="chat-image-preview">
          <img src={pendingUrl} alt="ตัวอย่างรูป" />
          <button
            className="nav-link tap-target"
            type="button"
            aria-label="ลบรูป"
            onClick={clearPending}
          >
            ลบรูป
          </button>
        </div>
      ) : null}
      {uploadPct != null ? (
        <div
          className="chat-upload-progress"
          data-testid="chat-upload-progress"
          role="progressbar"
          aria-valuenow={uploadPct}
          aria-valuemin={0}
          aria-valuemax={100}
          aria-label="กำลังอัปโหลดรูป"
        >
          <span style={{ width: `${uploadPct}%` }} />
        </div>
      ) : null}
      <form
        className="chat-composer"
        onSubmit={(e) => {
          e.preventDefault();
          void send();
        }}
      >
        <input
          ref={fileRef}
          className="visually-hidden"
          type="file"
          accept="image/jpeg,image/png,image/webp,.jpg,.jpeg,.png,.webp"
          data-testid="chat-attach-input"
          tabIndex={-1}
          onChange={(e) => {
            void onPickFile(e.target.files?.[0]);
          }}
        />
        <button
          className="icon-btn tap-target"
          type="button"
          aria-label="แนบรูป"
          data-testid="chat-attach"
          disabled={busy || !tripId}
          onClick={() => fileRef.current?.click()}
        >
          รูป
        </button>
        <input
          className="tap-target"
          placeholder="พิมพ์ข้อความถึงเพื่อนร่วมทาง…"
          aria-label="ข้อความถึงเพื่อนร่วมทาง"
          value={body}
          onChange={(e) => setBody(e.target.value)}
          maxLength={1000}
        />
        <button className="btn tap-target" type="submit" disabled={!canSend}>
          ส่ง
        </button>
      </form>
      {sendError ? (
        <p className="field-error" data-testid="chat-send-error">
          {sendError}
        </p>
      ) : null}
      {lightboxPath ? (
        <ChatLightbox path={lightboxPath} demo={demo} onClose={() => setLightboxPath(null)} />
      ) : null}
    </div>
  );
}
