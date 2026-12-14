import { Component, type ErrorInfo, type ReactNode } from 'react';

type Props = {
  children: ReactNode;
  fallback: ReactNode;
  resetKey?: string;
};

type State = { error: Error | null };

export class ErrorBoundary extends Component<Props, State> {
  state: State = { error: null };

  static getDerivedStateFromError(error: Error): State {
    return { error };
  }

  componentDidCatch(error: Error, _info: ErrorInfo): void {
    console.error(error);
  }

  componentDidUpdate(prevProps: Props): void {
    if (prevProps.resetKey !== this.props.resetKey && this.state.error) {
      this.setState({ error: null });
    }
  }

  render(): ReactNode {
    if (this.state.error) return this.props.fallback;
    return this.props.children;
  }
}

export function AppCrashFallback() {
  return (
    <main className="page" data-testid="app-error-fallback">
      <h1 className="page-title">มีข้อผิดพลาด</h1>
      <p>ไม่สามารถแสดงหน้านี้ได้ กรุณาลองใหม่</p>
      <a href="/" className="btn tap-target">
        กลับหน้าแรก
      </a>
    </main>
  );
}

export function MapCrashFallback() {
  return (
    <div className="map-placeholder" data-testid="map-error-fallback">
      แผนที่ไม่พร้อมใช้งาน · ระบบจะคำนวณระยะอ้อมให้
    </div>
  );
}
