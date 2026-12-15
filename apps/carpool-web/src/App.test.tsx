import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import { App } from './App';

vi.mock('./auth/AuthProvider', () => ({
  useAuth: () => ({
    user: null,
    session: null,
    configured: false,
    demo: true,
    loading: false,
  }),
}));

function renderApp(path: string) {
  return render(
    <MemoryRouter initialEntries={[path]}>
      <App />
    </MemoryRouter>,
  );
}

describe('App routes', () => {
  it('shows a Thai 404 with a home link for unknown paths', () => {
    renderApp('/this-page-does-not-exist');
    expect(screen.getByTestId('not-found')).toHaveTextContent('ไม่พบหน้านี้');
    expect(screen.getByRole('link', { name: 'กลับหน้าแรก' })).toHaveAttribute('href', '/');
  });

  it('redirects /trips to the home trip list', () => {
    renderApp('/trips');
    expect(screen.getByRole('heading', { name: 'หน้าแรก' })).toBeInTheDocument();
    expect(screen.queryByTestId('not-found')).toBeNull();
  });

  it('renders the features page, not the stub', () => {
    renderApp('/features');
    expect(screen.getByTestId('shipped-features')).toBeInTheDocument();
    expect(screen.getByTestId('ideas-section')).toBeInTheDocument();
    expect(screen.getByTestId('fare-formula')).toBeInTheDocument();
    expect(screen.queryByTestId('stub')).toBeNull();
  });
});
