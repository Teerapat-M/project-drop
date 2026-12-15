import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { createMapProvider } from './createMapProvider';
import { FallbackMapProvider, type MapProvider } from './MapProvider';
import {
  installMapsAuthFailureHook,
  isMapsAuthFailed,
  subscribeMapsAuthFailure,
} from './mapsAuth';

const fallback = new FallbackMapProvider();
const MapContext = createContext<MapProvider | null>(null);

export function MapsProvider({
  children,
  provider,
}: {
  children: ReactNode;
  provider?: MapProvider;
}) {
  const [authFailed, setAuthFailed] = useState(isMapsAuthFailed);
  useEffect(() => {
    installMapsAuthFailureHook();
    return subscribeMapsAuthFailure(() => setAuthFailed(true));
  }, []);
  const value = useMemo(() => {
    if (provider) return provider;
    if (authFailed) return fallback;
    return createMapProvider();
  }, [provider, authFailed]);
  return <MapContext.Provider value={value}>{children}</MapContext.Provider>;
}

export function useMapProvider(): MapProvider {
  return useContext(MapContext) ?? fallback;
}
