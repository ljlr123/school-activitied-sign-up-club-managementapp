import BuildProfile from 'BuildProfile';

// Emulator development uses hdc rport to the host service.
const DEVELOPMENT_API_BASE_URL: string = 'http://127.0.0.1:18080';

// Current public HTTPS endpoint. The IP certificate is short-lived and renewed
// by Caddy; replace this with https://api.<domain> once a filed domain is ready.
const RELEASE_API_BASE_URL: string = 'https://47.109.198.253';

export const API_BASE_URL: string = BuildProfile.DEBUG
  ? DEVELOPMENT_API_BASE_URL
  : RELEASE_API_BASE_URL;

export const IS_RELEASE_BUILD: boolean = !BuildProfile.DEBUG;
