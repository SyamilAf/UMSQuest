export default function FullPageLoader({ label = 'Loading...' }) {
  return (
    <div className="full-page-loader">
      <div className="spinner" />
      <p>{label}</p>
    </div>
  );
}
