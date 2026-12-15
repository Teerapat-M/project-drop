import { RATE_THB_PER_KM, computeFare } from '@drop/carpool-core';
import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it } from 'vitest';
import { thb } from '../lib/format';
import { FeaturesPage } from './FeaturesPage';

function renderPage() {
  return render(
    <MemoryRouter>
      <FeaturesPage />
    </MemoryRouter>,
  );
}

const taxiExample = computeFare({
  vehicle: 'taxi',
  mainRouteKm: 12,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true, detourKm: 1.5 },
    { id: 'C', open: true, booked: true },
  ],
});

const privateExample = computeFare({
  vehicle: 'private_car',
  mainRouteKm: 12,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true, detourKm: 1.5 },
    { id: 'C', open: true, booked: true },
    { id: 'driver', open: true, booked: true, role: 'owner_driver' },
  ],
});

const roundExample = computeFare({
  mainRouteKm: 10,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true },
    { id: 'C', open: true, booked: true },
  ],
});

describe('FeaturesPage', () => {
  it('renders shipped features, ideas, and the fare formula from carpool-core', () => {
    renderPage();

    expect(screen.getByRole('link', { name: 'กลับ' })).toHaveAttribute('href', '/');

    const shipped = screen.getByTestId('shipped-features');
    expect(shipped).toHaveTextContent('ฟีเจอร์ที่เปิดใช้แล้ว');
    expect(shipped).toHaveTextContent('เปิดใช้แล้ว');
    expect(shipped).toHaveTextContent('สร้างทริป');
    expect(shipped).toHaveTextContent('ค้นหาใกล้เคียงตามรัศมี');
    expect(shipped).toHaveTextContent('แชทกับเพื่อนร่วมทาง');
    expect(shipped).toHaveTextContent('ส่งรูปในแชท');
    expect(shipped).not.toHaveTextContent('ยังไม่ส่งรูป');
    expect(shipped).not.toHaveTextContent('แค่ข้อความ');
    expect(screen.getByTestId('feature-chat-images')).toHaveTextContent('เปิดใช้แล้ว');
    expect(shipped).toHaveTextContent('ซ่อนตำแหน่งปลายทางจริง');

    const ideas = screen.getByTestId('ideas-section');
    expect(ideas).toHaveTextContent('ไอเดีย / กำลังจะมา');
    expect(ideas).toHaveTextContent('ยืนยันตัวตนด้วย LINE Login และเบอร์โทร');
    expect(ideas).toHaveTextContent('LINE LIFF');
    expect(ideas).not.toHaveTextContent('ส่งรูปในแชท');
    expect(ideas).not.toHaveTextContent('กำลังทำ');
    expect(ideas).not.toHaveTextContent('กำลังพัฒนาอยู่ ตอนนี้แชทส่งได้แค่ข้อความ');
    expect(ideas).toHaveTextContent('PostGIS');
    expect(ideas).toHaveTextContent('หน้าเปล่า (กำลังพัฒนา)');
    expect(ideas).not.toHaveTextContent('ThaID');
    expect(ideas).not.toHaveTextContent('ระยะ C3');
    expect(ideas).not.toHaveTextContent('กำลังทำในพีอาร์แยก');

    const fare = screen.getByTestId('fare-formula');
    expect(fare).toHaveTextContent('สูตรค่าโดยสาร');
    expect(screen.getByTestId('fare-rate')).toHaveTextContent(String(RATE_THB_PER_KM));
    expect(fare).toHaveTextContent('เปิดและจองแล้ว');
    expect(fare).toHaveTextContent('สัมภาระไม่กระทบค่าโดยสาร');

    const example = screen.getByTestId('fare-example');
    const taxiA = taxiExample.persons.find((p) => p.id === 'A');
    const taxiB = taxiExample.persons.find((p) => p.id === 'B');
    const taxiC = taxiExample.persons.find((p) => p.id === 'C');
    const privA = privateExample.persons.find((p) => p.id === 'A');
    const privB = privateExample.persons.find((p) => p.id === 'B');
    const privC = privateExample.persons.find((p) => p.id === 'C');
    const privDriver = privateExample.persons.find((p) => p.id === 'driver');
    const roundA = roundExample.persons.find((p) => p.id === 'A');
    const roundB = roundExample.persons.find((p) => p.id === 'B');
    const roundC = roundExample.persons.find((p) => p.id === 'C');
    expect(example).toHaveTextContent(`A ${thb(taxiA?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`B ${thb(taxiB?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`C ${thb(taxiC?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`รวม ${thb(taxiExample.totalThb)}`);
    expect(example).toHaveTextContent(`A ${thb(privA?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`B ${thb(privB?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`C ${thb(privC?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`คนขับ ${thb(privDriver?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`รวม ${thb(privateExample.totalThb)}`);
    expect(example).toHaveTextContent(`A ${thb(roundA?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`B ${thb(roundB?.amountThb ?? 0)}`);
    expect(example).toHaveTextContent(`C ${thb(roundC?.amountThb ?? 0)}`);
  });
});
