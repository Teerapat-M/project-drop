import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, useLocation, useNavigate } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import { ErrorBoundary, MapCrashFallback } from '../components/ErrorBoundary';
import { MapsProvider } from './MapsProvider';
import { MapView } from './MapView';
import { createMockMapProvider } from '../test/mockMapProvider';

const CENTER = { lat: 13.75, lng: 100.5 };

describe('MapView', () => {
  it('warns instead of swallowing map render failures', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const provider = createMockMapProvider();
    provider.renderMap = () => {
      throw new Error('setAt');
    };
    render(
      <MemoryRouter initialEntries={['/trips/new']}>
        <MapsProvider provider={provider}>
          <MapView center={CENTER} />
        </MapsProvider>
      </MemoryRouter>,
    );
    await waitFor(() => {
      expect(warn).toHaveBeenCalled();
    });
    expect(screen.getByTestId('map-view')).toBeInTheDocument();
    warn.mockRestore();
  });

  it('resets the map error boundary when location.key changes', () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const provider = createMockMapProvider();
    function Boom(): never {
      throw new Error('setAt');
    }
    function Shell() {
      const location = useLocation();
      const nav = useNavigate();
      return (
        <>
          <button type="button" data-testid="go-b" onClick={() => nav('/trips/b')}>
            go
          </button>
          <ErrorBoundary fallback={<MapCrashFallback />} resetKey={location.key}>
            {location.pathname === '/trips/a' ? <Boom /> : <MapView center={CENTER} />}
          </ErrorBoundary>
        </>
      );
    }
    render(
      <MemoryRouter initialEntries={['/trips/a']}>
        <MapsProvider provider={provider}>
          <Shell />
        </MapsProvider>
      </MemoryRouter>,
    );
    expect(screen.getByTestId('map-error-fallback')).toBeInTheDocument();
    fireEvent.click(screen.getByTestId('go-b'));
    expect(screen.queryByTestId('map-error-fallback')).toBeNull();
    expect(screen.getByTestId('map-view')).toBeInTheDocument();
  });
});
