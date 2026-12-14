import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { LoginPage } from './LoginPage';

const { signInWithOtp, signInWithPassword, signUp } = vi.hoisted(() => ({
  signInWithOtp: vi.fn(),
  signInWithPassword: vi.fn(),
  signUp: vi.fn(),
}));

let authUser: { id: string } | null = null;

vi.mock('./AuthProvider', () => ({
  useAuth: () => ({
    user: authUser,
    session: authUser ? { user: authUser } : null,
    configured: true,
    demo: false,
    loading: false,
  }),
}));

vi.mock('../supabase', () => ({
  isSupabaseConfigured: () => true,
  getSupabase: () => ({
    auth: {
      signInWithOtp,
      signInWithPassword,
      signUp,
    },
  }),
}));

function renderLogin(path = '/login') {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/" element={<p data-testid="home">home</p>} />
        <Route path="/my-trips" element={<p data-testid="my-trips">my trips</p>} />
      </Routes>
    </MemoryRouter>,
  );
}

describe('LoginPage email link', () => {
  beforeEach(() => {
    authUser = null;
    signInWithOtp.mockReset();
    signInWithPassword.mockReset();
    signUp.mockReset();
    signInWithOtp.mockResolvedValue({ error: null });
    signInWithPassword.mockResolvedValue({ error: null });
    signUp.mockResolvedValue({ data: { session: null }, error: null });
  });

  it('uses a natural Thai email-link label, not มายากล', () => {
    renderLogin();
    expect(screen.getByRole('button', { name: 'ส่งลิงก์เข้าสู่ระบบทางอีเมล' })).toBeInTheDocument();
    expect(screen.queryByText(/มายากล/)).toBeNull();
    expect(screen.getByText(/อีเมลกับรหัสผ่าน หรือลิงก์เข้าสู่ระบบทางอีเมล/)).toBeInTheDocument();
  });

  it('shows the check-email hint after a successful send', async () => {
    renderLogin();
    fireEvent.change(screen.getByLabelText('อีเมล'), { target: { value: 'you@example.com' } });
    fireEvent.click(screen.getByRole('button', { name: 'ส่งลิงก์เข้าสู่ระบบทางอีเมล' }));
    await waitFor(() => {
      expect(screen.getByTestId('login-hint')).toHaveTextContent('เช็กอีเมลแล้วกดลิงก์เพื่อเข้าสู่ระบบ');
    });
    expect(signInWithOtp).toHaveBeenCalled();
    expect(signInWithOtp.mock.calls[0][0].options.emailRedirectTo).toBe(
      `${window.location.origin}/`,
    );
  });

  it('keeps a validated ?next= on the magic-link redirect', async () => {
    renderLogin('/login?next=/my-trips');
    fireEvent.change(screen.getByLabelText('อีเมล'), { target: { value: 'you@example.com' } });
    fireEvent.click(screen.getByRole('button', { name: 'ส่งลิงก์เข้าสู่ระบบทางอีเมล' }));
    await waitFor(() => {
      expect(signInWithOtp).toHaveBeenCalled();
    });
    expect(signInWithOtp.mock.calls[0][0].options.emailRedirectTo).toBe(
      `${window.location.origin}/my-trips`,
    );
  });

  it('maps Invalid login credentials to Thai', async () => {
    signInWithPassword.mockResolvedValue({ error: { message: 'Invalid login credentials' } });
    renderLogin();
    fireEvent.change(screen.getByLabelText('อีเมล'), { target: { value: 'you@example.com' } });
    fireEvent.change(screen.getByLabelText('รหัสผ่าน'), { target: { value: 'wrong' } });
    fireEvent.click(screen.getByRole('button', { name: 'เข้าสู่ระบบ' }));
    expect(await screen.findByTestId('auth-error')).toHaveTextContent('อีเมลหรือรหัสผ่านไม่ถูกต้อง');
  });

  it('returns to the intended internal path after login', () => {
    authUser = { id: 'u1' };
    renderLogin('/login?next=/my-trips');
    expect(screen.getByTestId('my-trips')).toBeInTheDocument();
  });

  it('drops an external next and lands on /', () => {
    authUser = { id: 'u1' };
    renderLogin('/login?next=https://evil.example');
    expect(screen.getByTestId('home')).toBeInTheDocument();
  });

  it('maps signup already-registered to Thai', async () => {
    signUp.mockResolvedValue({ error: { message: 'User already registered' }, data: { session: null } });
    renderLogin();
    fireEvent.click(screen.getByTestId('auth-mode-toggle'));
    fireEvent.change(screen.getByLabelText('อีเมล'), { target: { value: 'you@example.com' } });
    fireEvent.change(screen.getByLabelText('รหัสผ่าน'), { target: { value: 'secret12' } });
    fireEvent.click(screen.getByRole('button', { name: 'สมัครสมาชิก' }));
    expect(await screen.findByTestId('auth-error')).toHaveTextContent('อีเมลนี้ลงทะเบียนแล้ว');
  });
});
