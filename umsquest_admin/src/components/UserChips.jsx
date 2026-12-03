/** Pass guest for "Play as Guest" accounts (they are external underneath). */
export function TypeChip({ type, guest = false }) {
  if (guest) return <span className="chip chip-guest">Guest</span>;
  return (
    <span className={`chip ${type === 'student' ? 'chip-student' : 'chip-external'}`}>
      {type === 'student' ? 'Student' : 'External'}
    </span>
  );
}

export function StatusChip({ status }) {
  if (status === 'deleted') return <span className="chip chip-danger">Deletion unfinished</span>;
  if (status === 'suspended') return <span className="chip chip-danger">Suspended</span>;
  if (status === 'inactive') return <span className="chip chip-muted">Inactive</span>;
  return <span className="chip chip-ok">Active</span>;
}
