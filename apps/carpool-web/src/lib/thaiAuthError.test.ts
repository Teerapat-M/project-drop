import { describe, expect, it } from 'vitest';
import { thaiAuthError } from './thaiAuthError';

describe('thaiAuthError', () => {
  it('maps the common Supabase auth messages to Thai', () => {
    expect(thaiAuthError({ message: 'Invalid login credentials' })).toBe('อีเมลหรือรหัสผ่านไม่ถูกต้อง');
    expect(thaiAuthError({ message: 'Email not confirmed' })).toBe('กรุณายืนยันอีเมลก่อนเข้าสู่ระบบ');
    expect(thaiAuthError({ code: 'over_email_send_rate_limit', message: 'For security purposes' })).toBe(
      'พยายามบ่อยเกินไป กรุณารอสักครู่',
    );
    expect(thaiAuthError({ message: 'User already registered' })).toBe('อีเมลนี้ลงทะเบียนแล้ว');
    expect(thaiAuthError({ message: 'Password should be at least 6 characters' })).toBe(
      'รหัสผ่านอ่อนเกินไป',
    );
    expect(thaiAuthError({ message: 'Failed to fetch', name: 'TypeError' })).toBe(
      'เครือข่ายมีปัญหา กรุณาลองใหม่',
    );
    expect(thaiAuthError({ message: 'something else' })).toBe('ดำเนินการไม่สำเร็จ');
  });
});
