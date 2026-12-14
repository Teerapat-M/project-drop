import { Link } from 'react-router-dom';

export function NotFoundPage() {
  return (
    <main className="page" data-testid="not-found">
      <h1 className="page-title">ไม่พบหน้านี้</h1>
      <p className="lede">ลิงก์นี้ไม่มีหรือถูกย้ายแล้ว</p>
      <Link to="/" className="btn tap-target">
        กลับหน้าแรก
      </Link>
    </main>
  );
}
