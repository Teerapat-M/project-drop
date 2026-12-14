import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it, vi } from 'vitest';
import { MapsProvider } from '../maps/MapsProvider';
import { mockMatchMedia } from '../test/matchMedia';
import { FallbackMapProvider } from '../maps/MapProvider';
import { TripListPage } from './TripListPage';

vi.mock('../auth/AuthProvider', () => ({
  useAuth: () => ({
    user: { id: 'u1' },
    session: { user: { id: 'u1' } },
    configured: true,
    demo: false,
    loading: false,
  }),
}));

vi.mock('../supabase', () => ({
  isSupabaseConfigured: () => true,
  getSupabase: () => ({
    rpc: () =>
      Promise.resolve({
        data: [
          {
            id: 'live-1',
            kind: 'private',
            vehicle_type: 'sedan',
            car_icon: 'sedan',
            route_km: 80,
            depart_at: '2027-01-01T08:00:00+07:00',
            status: 'open',
            pickup_label: 'กรุงเทพฯ',
            dest_label: 'อยุธยา',
            pickup_lat: 13.75,
            pickup_lng: 100.5,
            dest_lat: 14.35,
            dest_lng: 100.57,
            trunk_w_cm: 100,
            trunk_h_cm: 50,
            trunk_l_cm: 50,
            open_seats: 3,
            bookable_seats: 4,
            owner_display_name: 'Bell',
            is_mine: false,
          },
        ],
        error: null,
      }),
  }),
}));

describe('live trip list sample mark', () => {
  it('does not show · ตัวอย่าง on live trips', async () => {
    mockMatchMedia(390);
    render(
      <MapsProvider provider={new FallbackMapProvider()}>
        <MemoryRouter>
          <TripListPage />
        </MemoryRouter>
      </MapsProvider>,
    );
    expect(await screen.findByTestId('trip-live-1')).toBeInTheDocument();
    expect(screen.getByTestId('list-kind-label')).not.toHaveTextContent('ตัวอย่าง');
    expect(screen.getByTestId('trip-estimate')).not.toHaveTextContent('ตัวอย่าง');
  });
});
