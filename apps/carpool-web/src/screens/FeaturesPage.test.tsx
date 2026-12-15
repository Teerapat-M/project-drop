import { RATE_THB_PER_KM } from '@drop/carpool-core';
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it } from 'vitest';
import { FeaturesPage } from './FeaturesPage';

function renderPage() {
  return render(
    <MemoryRouter>
      <FeaturesPage />
    </MemoryRouter>,
  );
}

describe('FeaturesPage', () => {
  it('renders shipped features, ideas, and the fare formula from carpool-core', () => {
    renderPage();

    const shipped = screen.getByTestId('shipped-features');
    expect(shipped).toHaveTextContent('ฟีเจอร์ที่เปิดใช้แล้ว');
    expect(shipped).toHaveTextContent('เปิดใช้แล้ว');
    expect(shipped).toHaveTextContent('สร้างทริป');
    expect(shipped).toHaveTextContent('ค้นหาใกล้เคียงตามรัศมี');
    expect(shipped).toHaveTextContent('แชทกับเพื่อนร่วมทาง');

    const ideas = screen.getByTestId('ideas-section');
    expect(ideas).toHaveTextContent('ไอเดีย / กำลังจะมา');
    expect(ideas).toHaveTextContent('ยืนยันตัวตนด้วย LINE Login และเบอร์โทร');
    expect(ideas).toHaveTextContent('LINE LIFF');
    expect(ideas).toHaveTextContent('ส่งรูปในแชท');
    expect(ideas).toHaveTextContent('กำลังทำ');
    expect(ideas).toHaveTextContent('PostGIS');
    expect(ideas).not.toHaveTextContent('ThaID');

    const fare = screen.getByTestId('fare-formula');
    expect(fare).toHaveTextContent('สูตรค่าโดยสาร');
    expect(screen.getByTestId('fare-rate')).toHaveTextContent(String(RATE_THB_PER_KM));
    expect(fare).toHaveTextContent('เปิดและจองแล้ว');
    expect(fare).toHaveTextContent('สัมภาระไม่กระทบค่าโดยสาร');
    expect(screen.getByTestId('fare-example')).toHaveTextContent('แท็กซี่');
    expect(screen.getByTestId('fare-example')).toHaveTextContent('รถส่วนตัว');
  });
});
