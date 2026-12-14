import { useState, type FormEvent } from 'react';
import { Navigate, useSearchParams } from 'react-router-dom';
import { safeNextPath } from '../lib/safeNextPath';
import { thaiAuthError } from '../lib/thaiAuthError';
import { getSupabase } from '../supabase';
import { useAuth } from './AuthProvider';

export function LoginPage() {
  const { user, configured, demo, loading } = useAuth();
  const [params] = useSearchParams();
  const next = safeNextPath(params.get('next'));
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [mode, setMode] = useState<'login' | 'signup'>('login');
  const [info, setInfo] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  if (!loading && (user || demo)) return <Navigate to={next} replace />;

  const onPassword = async (e: FormEvent) => {
    e.preventDefault();
    setError(null);
    setInfo(null);
    const supabase = getSupabase();
    if (!supabase) {
      setError('ยังไม่ได้ตั้ง VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY');
      return;
    }
    setBusy(true);
    if (mode === 'signup') {
      const { data, error: signError } = await supabase.auth.signUp({
        email: email.trim(),
        password,
      });
      setBusy(false);
      if (signError) setError(thaiAuthError(signError));
      else if (!data.session) setInfo('เช็กอีเมลเพื่อยืนยันบัญชี');
      return;
    }
    const { error: signError } = await supabase.auth.signInWithPassword({
      email: email.trim(),
      password,
    });
    setBusy(false);
    if (signError) setError(thaiAuthError(signError));
  };

  const onMagic = async () => {
    setError(null);
    setInfo(null);
    if (!email.trim()) {
      setError('กรอกอีเมลก่อน');
      return;
    }
    const supabase = getSupabase();
    if (!supabase) return;
    setBusy(true);
    const { error: otpError } = await supabase.auth.signInWithOtp({
      email: email.trim(),
      options: { emailRedirectTo: `${window.location.origin}${safeNextPath(next)}` },
    });
    setBusy(false);
    if (otpError) setError(thaiAuthError(otpError));
    else setInfo('เช็กอีเมลแล้วกดลิงก์เพื่อเข้าสู่ระบบ');
  };

  return (
    <main className="page" style={{ maxWidth: 420 }}>
      <h1 className="page-title">{mode === 'signup' ? 'สมัครสมาชิก' : 'เข้าสู่ระบบ'}</h1>
      <p className="lede">ใช้บัญชี Drop ชุดเดียว — อีเมลกับรหัสผ่าน หรือลิงก์เข้าสู่ระบบทางอีเมล</p>
      {!configured ? (
        <p className="muted">โหมดตัวอย่าง — ยังไม่ได้ตั้งค่า Supabase</p>
      ) : null}
      <form className="stack" onSubmit={(e) => void onPassword(e)}>
        <label className="field">
          อีเมล
          <input
            type="email"
            autoComplete="email"
            required
            value={email}
            onChange={(e) => setEmail(e.target.value)}
          />
        </label>
        <label className="field">
          รหัสผ่าน
          <input
            type="password"
            autoComplete={mode === 'signup' ? 'new-password' : 'current-password'}
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </label>
        {error ? (
          <p data-testid="auth-error" style={{ color: 'var(--drop-danger)', margin: 0 }}>
            {error}
          </p>
        ) : null}
        {info ? (
          <p data-testid="login-hint" style={{ color: 'var(--drop-success)', margin: 0 }}>
            {info}
          </p>
        ) : null}
        <button className="btn tap-target" type="submit" disabled={busy}>
          {mode === 'signup' ? 'สมัครสมาชิก' : 'เข้าสู่ระบบ'}
        </button>
        {mode === 'login' ? (
          <button className="btn ghost tap-target" type="button" onClick={() => void onMagic()} disabled={busy}>
            ส่งลิงก์เข้าสู่ระบบทางอีเมล
          </button>
        ) : null}
        <button
          className="nav-link tap-target"
          type="button"
          data-testid="auth-mode-toggle"
          onClick={() => {
            setMode((m) => (m === 'login' ? 'signup' : 'login'));
            setError(null);
            setInfo(null);
          }}
        >
          {mode === 'login' ? 'สมัครสมาชิก' : 'มีบัญชีแล้ว เข้าสู่ระบบ'}
        </button>
      </form>
    </main>
  );
}
