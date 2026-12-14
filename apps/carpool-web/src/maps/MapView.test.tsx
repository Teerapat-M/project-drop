import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter, useNavigate } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import { MapsProvider } from './MapsProvider';
import { MapView } from './MapView';
import { createMockMapProvider } from '../test/mockMapProvider';

const CENTER = { lat: 13.75, lng: 100.5 };

describe('MapView', () => {
  it('warns instead of swallowing map render failures', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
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
    expect(screen.getByTestId('map-error-fallback')).toHaveTextContent('ระบบจะคำนวณระยะอ้อมให้');
    warn.mockRestore();
  });

  it('resets the map error boundary when location.key changes', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const provider = createMockMapProvider();
    const okRender = provider.renderMap.bind(provider);
    let blowOnce = true;
    provider.renderMap = (container, options) => {
      if (blowOnce) {
        blowOnce = false;
        throw new Error("Cannot read properties of undefined (reading 'setAt')");
      }
      return okRender(container, options);
    };

    function Shell() {
      const nav = useNavigate();
      return (
        <>
          <button type="button" data-testid="go-b" onClick={() => nav('/trips/b')}>
            go
          </button>
          <MapView center={CENTER} />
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

    await waitFor(() => {
      expect(screen.getByTestId('map-error-fallback')).toHaveTextContent('ระบบจะคำนวณระยะอ้อมให้');
    });

    fireEvent.click(screen.getByTestId('go-b'));

    await waitFor(() => {
      expect(screen.queryByTestId('map-error-fallback')).toBeNull();
      expect(screen.getByTestId('map-view')).toBeInTheDocument();
    });
  });
});
