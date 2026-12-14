import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { AppCrashFallback, ErrorBoundary, MapCrashFallback } from './ErrorBoundary';

function Boom(): never {
  throw new Error('setAt');
}

describe('ErrorBoundary', () => {
  it('renders a generic Thai app fallback, not Maps copy', () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    render(
      <ErrorBoundary fallback={<AppCrashFallback />}>
        <Boom />
      </ErrorBoundary>,
    );
    expect(screen.getByTestId('app-error-fallback')).toHaveTextContent('ไม่สามารถแสดงหน้านี้ได้');
    expect(screen.getByTestId('app-error-fallback')).not.toHaveTextContent('ระบบจะคำนวณระยะอ้อมให้');
    expect(screen.getByRole('link', { name: 'กลับหน้าแรก' })).toHaveAttribute('href', '/');
  });

  it('map fallback keeps the Thai placeholder copy', () => {
    expect(render(<MapCrashFallback />).getByTestId('map-error-fallback')).toHaveTextContent(
      'ระบบจะคำนวณระยะอ้อมให้',
    );
  });

  it('resets when resetKey changes', () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    let explode = true;
    function MaybeBoom() {
      if (explode) throw new Error('boom');
      return <p data-testid="recovered">ok</p>;
    }
    const { rerender } = render(
      <ErrorBoundary fallback={<AppCrashFallback />} resetKey="a">
        <MaybeBoom />
      </ErrorBoundary>,
    );
    expect(screen.getByTestId('app-error-fallback')).toBeInTheDocument();
    explode = false;
    rerender(
      <ErrorBoundary fallback={<AppCrashFallback />} resetKey="b">
        <MaybeBoom />
      </ErrorBoundary>,
    );
    expect(screen.getByTestId('recovered')).toHaveTextContent('ok');
  });
});
