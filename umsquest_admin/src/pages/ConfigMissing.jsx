export default function ConfigMissing() {
  return (
    <div className="config-missing">
      <div className="login-card">
        <h2>Firebase is not configured</h2>
        <p>
          Copy <code>.env.example</code> to <code>.env</code>, fill in the Web app config from
          Firebase Console → Project settings → Your apps, then restart <code>npm run dev</code>.
        </p>
      </div>
    </div>
  );
}
