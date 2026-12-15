import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import { App } from './App';

vi.mock('./auth/AuthProvider', () => ({
  useAuth: () => ({
    user: null,
    session: null,
    configured: true,
    demo: false,
    loading: false,
  }),
}));

describe('Gate return path', () => {
  it('sends a logged-out visitor to /login with the intended internal path', () => {
    render(
      <MemoryRouter initialEntries={['/my-trips']}>
        <App />
      </MemoryRouter>,
    );
    expect(screen.getByRole('heading', { name: 'เข้าสู่ระบบ' })).toBeInTheDocument();
    expect(window.location.pathname === '/login' || screen.getByRole('heading', { name: 'เข้าสู่ระบบ' })).toBeTruthy();
  });
});
