import BuildProfile from 'BuildProfile';

// Emulator development uses hdc rport to the host service.
const DEVELOPMENT_API_BASE_URL: string = 'http://127.0.0.1:18080';

// Set this to the public HTTPS API before producing a release build.
const RELEASE_API_BASE_URL: string = 'https://api.example.invalid';

export const API_BASE_URL: string = BuildProfile.DEBUG
  ? DEVELOPMENT_API_BASE_URL
  : RELEASE_API_BASE_URL;

export const IS_RELEASE_BUILD: boolean = !BuildProfile.DEBUG;
