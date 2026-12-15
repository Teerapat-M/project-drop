type AuthLike = {
  message?: string;
  code?: string;
  status?: number;
  name?: string;
};

const BY_CODE: Record<string, string> = {
  invalid_credentials: 'อีเมลหรือรหัสผ่านไม่ถูกต้อง',
  email_not_confirmed: 'กรุณายืนยันอีเมลก่อนเข้าสู่ระบบ',
  over_email_send_rate_limit: 'พยายามบ่อยเกินไป กรุณารอสักครู่',
  user_already_exists: 'อีเมลนี้ลงทะเบียนแล้ว',
  email_exists: 'อีเมลนี้ลงทะเบียนแล้ว',
  weak_password: 'รหัสผ่านอ่อนเกินไป',
  otp_expired: 'รหัสหมดอายุ กรุณาขอใหม่',
  same_password: 'รหัสผ่านใหม่ต้องต่างจากเดิม',
  session_not_found: 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่',
  bad_jwt: 'เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่',
  validation_failed: 'ข้อมูลไม่ถูกต้อง',
  email_address_invalid: 'อีเมลไม่ถูกต้อง',
  signup_disabled: 'ยังไม่เปิดรับสมัครสมาชิก',
  user_banned: 'บัญชีถูกระงับ',
  captcha_failed: 'ยืนยันแคปช่าไม่สำเร็จ',
};

function blobOf(err: AuthLike | string | unknown): string {
  if (typeof err === 'string') return err;
  if (err && typeof err === 'object') {
    const e = err as AuthLike;
    return `${e.code ?? ''} ${e.message ?? ''} ${e.name ?? ''}`;
  }
  return String(err ?? '');
}

function statusOf(err: AuthLike | string | unknown): number | undefined {
  if (err && typeof err === 'object' && 'status' in err) {
    const n = Number((err as AuthLike).status);
    return Number.isFinite(n) ? n : undefined;
  }
  return undefined;
}

function codeOf(err: AuthLike | string | unknown): string {
  if (err && typeof err === 'object') {
    const code = (err as AuthLike).code;
    if (typeof code === 'string') return code.toLowerCase();
  }
  return '';
}

/** Map Supabase Auth errors to Thai. */
export function thaiAuthError(err: AuthLike | string | unknown): string {
  const code = codeOf(err);
  if (code && BY_CODE[code]) return BY_CODE[code];

  const status = statusOf(err);
  if (status != null && status >= 500 && status <= 599) {
    return 'เซิร์ฟเวอร์มีปัญหา กรุณาลองใหม่';
  }
  if (status === 429) {
    return BY_CODE.over_email_send_rate_limit;
  }

  const blob = blobOf(err).toLowerCase();

  if (/invalid login credentials|invalid_credentials/.test(blob)) {
    return BY_CODE.invalid_credentials;
  }
  if (/email not confirmed|email_not_confirmed/.test(blob)) {
    return BY_CODE.email_not_confirmed;
  }
  if (/over_email_send_rate_limit|rate.?limit|too many requests|for security purposes/.test(blob)) {
    return BY_CODE.over_email_send_rate_limit;
  }
  if (/user already registered|already been registered|user_already_exists|already registered|email_exists/.test(blob)) {
    return BY_CODE.user_already_exists;
  }
  if (/weak.?password|password should be|password_too_short|password is known/.test(blob)) {
    return BY_CODE.weak_password;
  }
  if (/otp_expired|otp expired|token has expired/.test(blob)) {
    return BY_CODE.otp_expired;
  }
  if (/same_password|same password/.test(blob)) {
    return BY_CODE.same_password;
  }
  if (/session_not_found|session not found|bad_jwt/.test(blob)) {
    return BY_CODE.session_not_found;
  }
  if (/validation_failed/.test(blob)) {
    return BY_CODE.validation_failed;
  }
  if (/email_address_invalid|invalid email/.test(blob)) {
    return BY_CODE.email_address_invalid;
  }
  if (/signup_disabled|signups? not allowed/.test(blob)) {
    return BY_CODE.signup_disabled;
  }
  if (/user_banned/.test(blob)) {
    return BY_CODE.user_banned;
  }
  if (/captcha_failed/.test(blob)) {
    return BY_CODE.captcha_failed;
  }
  if (/\binternal server error\b|\binternal_server_error\b/.test(blob)) {
    return 'เซิร์ฟเวอร์มีปัญหา กรุณาลองใหม่';
  }
  if (/failed to fetch|networkerror|network request failed|load failed/.test(blob)) {
    return 'เครือข่ายมีปัญหา กรุณาลองใหม่';
  }
  return 'ดำเนินการไม่สำเร็จ';
}
