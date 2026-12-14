/** Internal path only: single leading slash, no scheme, no backslash, no //. */
export function safeNextPath(raw: string | null | undefined): string {
  if (raw == null || raw === '') return '/';
  let path = raw;
  try {
    path = decodeURIComponent(raw);
  } catch {
    return '/';
  }
  if (!path.startsWith('/') || path.startsWith('//')) return '/';
  if (path.includes('\\')) return '/';
  if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(path) || path.includes('://')) return '/';
  return path;
}
