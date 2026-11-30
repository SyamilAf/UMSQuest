import { useEffect, useRef, useState } from 'react';

/**
 * Confirmation step before any account change.
 * - tone: 'danger' (red confirm button) or 'primary' (green)
 * - withReason: shows an optional reason box; its text is passed to onConfirm
 * onConfirm may be async; errors it throws are shown inside the dialog.
 */
export default function ConfirmDialog({
  title,
  message,
  confirmLabel,
  tone = 'danger',
  withReason = false,
  reasonLabel = 'Reason (optional)',
  reasonPlaceholder = '',
  onConfirm,
  onCancel,
}) {
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const cancelRef = useRef(null);

  useEffect(() => {
    cancelRef.current?.focus();
    const onKey = (e) => {
      if (e.key === 'Escape' && !busy) {
        e.stopPropagation();
        onCancel();
      }
    };
    // Capture phase, so Escape closes this dialog before the drawer underneath.
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [busy, onCancel]);

  async function handleConfirm() {
    setBusy(true);
    setError('');
    try {
      await onConfirm(reason);
    } catch (err) {
      console.warn('[confirm]', err);
      setError(
        err?.code === 'permission-denied'
          ? 'Firestore blocked this change. Check that the latest rules are published.'
          : 'Something went wrong. Please try again.',
      );
      setBusy(false);
    }
  }

  return (
    <div className="modal-layer" role="alertdialog" aria-modal="true" aria-labelledby="confirm-title">
      <button type="button" className="modal-backdrop" aria-label="Cancel" onClick={() => !busy && onCancel()} />
      <div className="modal">
        <span className={`modal-icon ${tone}`}>{tone === 'danger' ? '!' : '✓'}</span>
        <h3 id="confirm-title">{title}</h3>
        <p className="modal-message">{message}</p>

        {withReason && (
          <label className="field modal-field">
            <span>{reasonLabel}</span>
            <textarea
              rows={3}
              maxLength={300}
              placeholder={reasonPlaceholder}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              disabled={busy}
            />
          </label>
        )}

        {error && <div className="form-error">{error}</div>}

        <div className="modal-actions">
          <button type="button" ref={cancelRef} className="btn btn-ghost" onClick={onCancel} disabled={busy}>
            Cancel
          </button>
          <button type="button" className={`btn ${tone === 'danger' ? 'btn-danger' : 'btn-primary'}`} onClick={handleConfirm} disabled={busy}>
            {busy ? 'Saving…' : confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
}
