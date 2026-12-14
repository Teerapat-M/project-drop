type AuthLike = {
  message?: string;
  code?: string;
  status?: number;
  name?: string;
};

function blobOf(err: AuthLike | string | unknown): string {
  if (typeof err === 'string') return err;
  if (err && typeof err === 'object') {
    const e = err as AuthLike;
    return `${e.code ?? ''} ${e.message ?? ''} ${e.name ?? ''}`;
  }
  return String(err ?? '');
}

/** Map Supabase Auth errors to Thai. */
export function thaiAuthError(err: AuthLike | string | unknown): string {
  const blob = blobOf(err).toLowerCase();
  if (/invalid login credentials|invalid_credentials/.test(blob)) {
    return 'อีเมลหรือรหัสผ่านไม่ถูกต้อง';
  }
  if (/email not confirmed|email_not_confirmed/.test(blob)) {
    return 'กรุณายืนยันอีเมลก่อนเข้าสู่ระบบ';
  }
  if (
    /over_email_send_rate_limit|rate.?limit|too many requests|for security purposes|429/.test(
      blob,
    )
  ) {
    return 'พยายามบ่อยเกินไป กรุณารอสักครู่';
  }
  if (/user already registered|already been registered|user_already_exists|already registered/.test(blob)) {
    return 'อีเมลนี้ลงทะเบียนแล้ว';
  }
  if (/weak.?password|password should be|password_too_short|password is known/.test(blob)) {
    return 'รหัสผ่านอ่อนเกินไป';
  }
  if (/failed to fetch|networkerror|network request failed|load failed|fetch/.test(blob)) {
    return 'เครือข่ายมีปัญหา กรุณาลองใหม่';
  }
  return 'ดำเนินการไม่สำเร็จ';
}
