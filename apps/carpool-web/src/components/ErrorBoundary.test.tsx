import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import { AppCrashFallback, ErrorBoundary, MapCrashFallback } from './ErrorBoundary';

function Boom(): never {
  throw new Error('setAt');
}

describe('ErrorBoundary', () => {
  it('renders the Thai app fallback instead of a white screen', () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    render(
      <ErrorBoundary fallback={<AppCrashFallback />}>
        <Boom />
      </ErrorBoundary>,
    );
    expect(screen.getByTestId('app-error-fallback')).toHaveTextContent('ระบบจะคำนวณระยะอ้อมให้');
    expect(screen.getByRole('link', { name: 'กลับหน้าแรก' })).toHaveAttribute('href', '/');
  });

  it('map fallback keeps the Thai placeholder copy', () => {
    expect(render(<MapCrashFallback />).getByTestId('map-error-fallback')).toHaveTextContent(
      'ระบบจะคำนวณระยะอ้อมให้',
    );
  });
});
