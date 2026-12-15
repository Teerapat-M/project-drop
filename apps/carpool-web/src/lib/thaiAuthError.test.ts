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

  it('distinguishes 5xx from a network failure', () => {
    expect(thaiAuthError({ status: 500, message: 'Failed to fetch' })).toBe(
      'เซิร์ฟเวอร์มีปัญหา กรุณาลองใหม่',
    );
    expect(thaiAuthError({ status: 503, message: 'Internal server error' })).toBe(
      'เซิร์ฟเวอร์มีปัญหา กรุณาลองใหม่',
    );
    expect(thaiAuthError({ message: 'Failed to fetch' })).toBe('เครือข่ายมีปัญหา กรุณาลองใหม่');
  });

  it('maps remaining common Supabase auth codes', () => {
    expect(thaiAuthError({ code: 'otp_expired' })).toBe('รหัสหมดอายุ กรุณาขอใหม่');
    expect(thaiAuthError({ code: 'same_password' })).toBe('รหัสผ่านใหม่ต้องต่างจากเดิม');
    expect(thaiAuthError({ code: 'session_not_found' })).toBe('เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่');
    expect(thaiAuthError({ code: 'validation_failed' })).toBe('ข้อมูลไม่ถูกต้อง');
    expect(thaiAuthError({ code: 'email_address_invalid' })).toBe('อีเมลไม่ถูกต้อง');
    expect(thaiAuthError({ code: 'signup_disabled' })).toBe('ยังไม่เปิดรับสมัครสมาชิก');
    expect(thaiAuthError({ code: 'user_banned' })).toBe('บัญชีถูกระงับ');
    expect(thaiAuthError({ code: 'email_exists' })).toBe('อีเมลนี้ลงทะเบียนแล้ว');
    expect(thaiAuthError({ code: 'captcha_failed' })).toBe('ยืนยันแคปช่าไม่สำเร็จ');
    expect(thaiAuthError({ code: 'bad_jwt' })).toBe('เซสชันหมดอายุ กรุณาเข้าสู่ระบบใหม่');
  });

  it('uses status/code for rate limit and does not treat a 500 expired as OTP', () => {
    expect(thaiAuthError({ status: 429, message: 'slow down' })).toBe(
      'พยายามบ่อยเกินไป กรุณารอสักครู่',
    );
    expect(thaiAuthError({ code: 'over_email_send_rate_limit' })).toBe(
      'พยายามบ่อยเกินไป กรุณารอสักครู่',
    );
    expect(thaiAuthError({ status: 500, message: 'token has expired' })).toBe(
      'เซิร์ฟเวอร์มีปัญหา กรุณาลองใหม่',
    );
    expect(thaiAuthError({ message: 'Error 429 from gateway' })).toBe('ดำเนินการไม่สำเร็จ');
  });
});
