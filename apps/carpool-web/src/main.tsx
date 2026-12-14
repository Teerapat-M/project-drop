import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import { AuthProvider } from './auth/AuthProvider';
import { AppCrashFallback, ErrorBoundary } from './components/ErrorBoundary';
import { MapsProvider } from './maps/MapsProvider';
import { App } from './App';
import './index.css';

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary fallback={<AppCrashFallback />}>
      <AuthProvider>
        <MapsProvider>
          <BrowserRouter>
            <App />
          </BrowserRouter>
        </MapsProvider>
      </AuthProvider>
    </ErrorBoundary>
  </StrictMode>,
);
