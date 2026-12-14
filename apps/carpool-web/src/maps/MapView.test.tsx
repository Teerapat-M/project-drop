import { render, screen, waitFor } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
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
});
