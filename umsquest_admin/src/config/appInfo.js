import { version as portalVersion } from '../../package.json';

// Version numbers shown in Settings > About.
// The admin portal's comes from package.json. Keep MOBILE_APP_VERSION in step
// with the version shown in the mobile app's Settings screen when you release it.
export const ADMIN_PORTAL_VERSION = portalVersion;
export const MOBILE_APP_VERSION = '2.0.0 (Beta)';

export const TECH_STACK = [
  { label: 'Mobile app', value: 'Flutter (Dart)' },
  { label: 'Admin portal', value: 'React with Vite (JavaScript)' },
  { label: 'Sign-in', value: 'Firebase Authentication' },
  { label: 'Database', value: 'Cloud Firestore' },
  { label: 'Maps', value: 'Mapbox' },
];
