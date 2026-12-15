import { Link } from 'react-router-dom';
import {
  MAX_DROPOFF_RIDERS,
  PICKUP_REVEAL_BEFORE_MS,
  PRIVACY_OFFSET_KM_MAX,
  PRIVACY_OFFSET_KM_MIN,
  RATE_THB_PER_KM,
  SEARCH_RADIUS_KM_DEFAULT,
  SEARCH_RADIUS_KM_MAX,
  SEARCH_RADIUS_KM_MIN,
  computeFare,
} from '@drop/carpool-core';
import { thb } from '../lib/format';

type Status = 'done' | 'idea' | 'progress';

const STATUS_LABEL: Record<Status, string> = {
  done: 'เปิดใช้แล้ว',
  idea: 'ไอเดีย',
  progress: 'กำลังทำ',
};

type Item = {
  id: string;
  status: Status;
  title: string;
  body: string;
};

const REVEAL_MIN = PICKUP_REVEAL_BEFORE_MS / 60_000;

const SHIPPED: Item[] = [
  {
    id: 'create',
    status: 'done',
    title: 'สร้างทริป',
    body: 'กำหนดจุดขึ้น–ลง จุดแวะ เวลาออกเดินทาง ที่นั่ง และท้ายรถ ทั้งแท็กซี่และรถส่วนตัว',
  },
  {
    id: 'discover',
    status: 'done',
    title: 'ค้นหาและดูรายการทริป',
    body: 'หน้าแรกแสดงทริปที่เปิดอยู่ แยกแท็กซี่กับรถส่วนตัว',
  },
  {
    id: 'nearby',
    status: 'done',
    title: 'ค้นหาใกล้เคียงตามรัศมี',
    body: `เลือกจุดขึ้นหรือจุดลง แล้วกรองทริปในรัศมี ${SEARCH_RADIUS_KM_MIN}–${SEARCH_RADIUS_KM_MAX} กม. (ค่าเริ่มต้น ${SEARCH_RADIUS_KM_DEFAULT} กม.)`,
  },
  {
    id: 'privacy',
    status: 'done',
    title: 'เลื่อนจุดรับ–ส่งเพื่อความเป็นส่วนตัว',
    body: `คนที่ยังไม่จองเห็นจุดรับที่เลื่อนประมาณ ${PRIVACY_OFFSET_KM_MIN}–${PRIVACY_OFFSET_KM_MAX} กม. และป้ายหยาบ (จังหวัด หรือ “พื้นที่ใกล้เคียง”) จุดลงเลื่อนแบบเดียวกันเฉพาะเมื่อเจ้าของเปิด “ซ่อนตำแหน่งปลายทางจริง” (ค่าเริ่มต้นปิด) ผู้จองเห็นจุดรับจริง ${REVEAL_MIN} นาทีก่อนออกเดินทาง`,
  },
  {
    id: 'seats',
    status: 'done',
    title: 'เลือกที่นั่ง',
    body: 'แผนที่ที่นั่งบนรถ มองจากด้านบน เปิด–ปิดที่นั่งได้ตอนสร้างทริป',
  },
  {
    id: 'booking',
    status: 'done',
    title: 'จองและเข้าร่วมทริป',
    body: 'เลือกที่นั่ง จุดลง แล้วยืนยันการจอง ถ้ามีคนจองที่นั่งนั้นไปก่อนแล้ว จะจองซ้ำไม่ได้',
  },
  {
    id: 'fare-split',
    status: 'done',
    title: 'หารค่าโดยสาร',
    body: `ค่าเส้นทางหลัก ${RATE_THB_PER_KM} บาท/กม. หารเท่ากันเฉพาะที่นั่งที่เปิดและมีคนจอง`,
  },
  {
    id: 'detour',
    status: 'done',
    title: 'ค่าอ้อมไป–กลับ',
    body: `จุดลงนอกเส้นทางคิด ${RATE_THB_PER_KM} บาท/กม. × 2 (ไป–กลับ) จ่ายเฉพาะคนที่ขอ ไม่นับในระยะทางหลัก`,
  },
  {
    id: 'dropoff',
    status: 'done',
    title: 'ลำดับลงรถ',
    body: `เรียงจุดลงให้ระยะรวมสั้นสุด เมื่อมีผู้โดยสารไม่เกิน ${MAX_DROPOFF_RIDERS} คน`,
  },
  {
    id: 'fare-summary',
    status: 'done',
    title: 'สรุปค่าโดยสาร',
    body: 'แสดงส่วนของแต่ละคน ค่าอ้อม และยอดรวม รถส่วนตัวติดป้ายหารค่าใช้จ่าย ไม่ใช่ค่าจ้าง',
  },
  {
    id: 'chat',
    status: 'done',
    title: 'แชทกับเพื่อนร่วมทาง',
    body: 'เปิดแผ่นแชทจากทริปที่คุณสร้างหรือจอง ส่งข้อความได้ (ยังไม่ส่งรูป)',
  },
  {
    id: 'maps-fallback',
    status: 'done',
    title: 'แผนที่สำรองเมื่อ Google Maps ไม่พร้อม',
    body: 'ถ้าคีย์ถูกบล็อกหรือปฏิเสธ แอปใช้โหมดสำรอง คำนวณระยะอ้อมต่อได้ และพิมพ์ที่อยู่เองได้',
  },
  {
    id: 'error-boundary',
    status: 'done',
    title: 'หน้าข้อผิดพลาดทั้งแอป',
    body: 'ถ้าหน้าพัง จะแสดงข้อความภาษาไทยและปุ่มกลับหน้าแรก',
  },
  {
    id: 'past-depart',
    status: 'done',
    title: 'ไม่ให้ตั้งเวลาออกเดินทางในอดีต',
    body: 'ทั้งตอนสร้างทริปและฝั่งฐานข้อมูล เวลาออกต้องเป็นอนาคต',
  },
  {
    id: 'hide-past',
    status: 'done',
    title: 'หน้าค้นหาไม่แสดงทริปที่ออกแล้ว',
    body: 'รายการค้นหาเหลือเฉพาะทริปที่ยังไม่ถึงเวลาออกเดินทาง',
  },
  {
    id: 'login-next',
    status: 'done',
    title: 'กลับหน้าที่ตั้งใจไว้หลังเข้าสู่ระบบ',
    body: 'ถ้าถูกพาไปหน้าล็อกอิน จะกลับไปหน้าที่เปิดไว้เดิม',
  },
  {
    id: 'thai-auth',
    status: 'done',
    title: 'ข้อผิดพลาดเข้าสู่ระบบเป็นภาษาไทย',
    body: 'อีเมล รหัสผ่าน และลิงก์เข้าสู่ระบบ แสดงข้อความผิดพลาดเป็นไทย',
  },
  {
    id: 'not-found',
    status: 'done',
    title: 'หน้า 404 ภาษาไทย',
    body: 'ลิงก์ที่ไม่มีแสดง “ไม่พบหน้านี้” พร้อมปุ่มกลับหน้าแรก',
  },
  {
    id: 'saved-addresses',
    status: 'done',
    title: 'ที่อยู่ที่บันทึกในบัญชี',
    body: 'บันทึกบ้าน ที่ทำงาน หรือที่อยู่อื่นไว้ใช้ซ้ำ',
  },
  {
    id: 'my-trips',
    status: 'done',
    title: 'ทริปของคุณ',
    body: 'ดูทริปที่สร้างและที่จอง แยกกำลังจะไปกับที่ผ่านมา',
  },
  {
    id: 'history',
    status: 'done',
    title: 'ประวัติทริป',
    body: 'ทริปที่เสร็จแล้วหรือยกเลิก จ่ายกันเองนอกแอป',
  },
  {
    id: 'luggage',
    status: 'done',
    title: 'ขนาดท้ายรถและสัมภาระ',
    body: 'ใส่ขนาดกระเป๋าได้เพื่อดูพื้นที่ท้ายรถ สัมภาระไม่กระทบค่าโดยสาร',
  },
];

const IDEAS: Item[] = [
  {
    id: 'c3-line-phone',
    status: 'idea',
    title: 'ยืนยันตัวตนด้วย LINE Login และเบอร์โทร',
    body: 'ไอเดีย: เข้าสู่ระบบด้วย LINE แล้วผูกเบอร์โทร เพื่อยืนยันว่าเป็นคนจริง',
  },
  {
    id: 'liff-oa',
    status: 'idea',
    title: 'LINE LIFF และบัญชีทางการ LINE',
    body: 'ไอเดีย: เปิดแอปใน LINE และใช้บัญชีทางการส่งการแจ้งเตือนทริป',
  },
  {
    id: 'chat-images',
    status: 'progress',
    title: 'ส่งรูปในแชท',
    body: 'กำลังพัฒนาอยู่ ตอนนี้แชทส่งได้แค่ข้อความ',
  },
  {
    id: 'postgis',
    status: 'idea',
    title: 'ดัชนีเชิงพื้นที่ให้ค้นหาใกล้เคียงเร็วขึ้น',
    body: 'ไอเดีย: ใส่ดัชนี PostGIS/GiST เมื่อมีทริปมากขึ้น ตอนนี้ค้นด้วยกรอบพิกัดและจุดบนเส้นทาง',
  },
  {
    id: 'parcels',
    status: 'idea',
    title: 'ฝากส่งของไปกับทริป',
    body: 'ไอเดีย: ส่งพัสดุไปกับเพื่อนร่วมทาง — หน้านี้อยู่ในแอปแล้วแต่ยังเป็นหน้าเปล่า (กำลังพัฒนา)',
  },
  {
    id: 'donate',
    status: 'idea',
    title: 'สนับสนุนแอป',
    body: 'ไอเดีย: บริจาคเพื่อช่วยค่าบริการ — หน้านี้อยู่ในแอปแล้วแต่ยังเป็นหน้าเปล่า (กำลังพัฒนา)',
  },
];

const EXAMPLE_KM = 12;
const EXAMPLE_DETOUR_KM = 1.5;
const ROUND_KM = 10;

const taxiExample = computeFare({
  vehicle: 'taxi',
  mainRouteKm: EXAMPLE_KM,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true, detourKm: EXAMPLE_DETOUR_KM },
    { id: 'C', open: true, booked: true },
  ],
});

const privateExample = computeFare({
  vehicle: 'private_car',
  mainRouteKm: EXAMPLE_KM,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true, detourKm: EXAMPLE_DETOUR_KM },
    { id: 'C', open: true, booked: true },
    { id: 'driver', open: true, booked: true, role: 'owner_driver' },
  ],
});

const roundExample = computeFare({
  mainRouteKm: ROUND_KM,
  seats: [
    { id: 'A', open: true, booked: true },
    { id: 'B', open: true, booked: true },
    { id: 'C', open: true, booked: true },
  ],
});

function FeatureCard({ item }: { item: Item }) {
  return (
    <article className="card feature-card" data-testid={`feature-${item.id}`}>
      <div className="feature-head">
        <h3 className="feature-title">{item.title}</h3>
        <span className={`badge ${item.status}`}>{STATUS_LABEL[item.status]}</span>
      </div>
      <p className="muted" style={{ margin: 0 }}>
        {item.body}
      </p>
    </article>
  );
}

export function FeaturesPage() {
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

  return (
    <main className="page">
      <div className="page-head">
        <Link to="/" className="nav-link tap-target" aria-label="กลับ">
          ←
        </Link>
        <h1 className="page-title">ฟีเจอร์และไอเดีย</h1>
        <span className="page-head-spacer" />
      </div>
      <p className="lede">สิ่งที่เปิดใช้แล้วในแอปนี้ และสิ่งที่ยังเป็นไอเดียหรือกำลังจะมา</p>

      <section className="stack" data-testid="shipped-features">
        <h2 className="section-title">ฟีเจอร์ที่เปิดใช้แล้ว</h2>
        {SHIPPED.map((item) => (
          <FeatureCard key={item.id} item={item} />
        ))}
      </section>

      <section className="stack" data-testid="ideas-section">
        <h2 className="section-title">ไอเดีย / กำลังจะมา</h2>
        {IDEAS.map((item) => (
          <FeatureCard key={item.id} item={item} />
        ))}
      </section>

      <section className="stack" data-testid="fare-formula">
        <h2 className="section-title">สูตรค่าโดยสาร</h2>
        <article className="card stack">
          <p style={{ margin: 0 }}>
            อัตรา <strong data-testid="fare-rate">{RATE_THB_PER_KM}</strong> บาท/กม. บนเส้นทางหลัก
          </p>
          <ul className="feature-bullets">
            <li>
              ค่าหลัก = ระยะทางหลัก (กม.) × {RATE_THB_PER_KM} บาท แล้วหารเท่ากันเฉพาะที่นั่งที่{' '}
              <strong>เปิดและจองแล้ว</strong> ที่นั่งปิดหรือยังไม่จองจ่าย 0
            </li>
            <li>
              แท็กซี่: คนขับแท็กซี่ไม่ร่วมหาร — หารเฉพาะผู้โดยสารที่นั่งจริง
            </li>
            <li>
              รถส่วนตัว: คนขับนับเป็นผู้หาร 1 คน (แชร์ค่าใช้จ่ายอย่างเดียว <strong>ไม่มีค่าจ้าง</strong>{' '}
              ไม่มีใครได้กำไรจากแอป)
            </li>
            <li>
              จุดลงนอกเส้นทางที่ผู้โดยสารขอ: ระยะอ้อม × 2 (ไป–กลับ) × {RATE_THB_PER_KM} บาท จ่ายเฉพาะคนนั้น
              ระยะอ้อมไม่นับในระยะทางหลัก
            </li>
            <li>สัมภาระไม่กระทบค่าโดยสาร</li>
            <li>
              คิดเป็นสตางค์จำนวนเต็ม เศษสตางค์ที่หารไม่ลงตัวจะไปให้คนแรกๆ ในรายชื่อผู้หาร เพื่อให้ยอดรวมตรงเป๊ะ
            </li>
          </ul>
        </article>

        <article className="card stack" data-testid="fare-example">
          <h3 className="feature-title">ตัวอย่าง</h3>
          <p className="muted" style={{ margin: 0 }}>
            เส้นทางหลัก {EXAMPLE_KM} กม. ผู้โดยสาร A B C · B ขออ้อม {EXAMPLE_DETOUR_KM} กม. · อัตรา{' '}
            {RATE_THB_PER_KM} บาท/กม.
          </p>
          <p style={{ margin: 0 }}>
            ค่าหลัก {EXAMPLE_KM} × {RATE_THB_PER_KM} = {thb(taxiExample.mainFareThb)} บาท · ค่าอ้อมของ B ={' '}
            {EXAMPLE_DETOUR_KM} × 2 × {RATE_THB_PER_KM} = {thb(taxiB?.breakdown.detourThb ?? 0)} บาท
          </p>
          <p style={{ margin: 0 }}>
            <strong>แท็กซี่</strong> หาร 3 คน: A {thb(taxiA?.amountThb ?? 0)} · B {thb(taxiB?.amountThb ?? 0)} · C{' '}
            {thb(taxiC?.amountThb ?? 0)} รวม {thb(taxiExample.totalThb)} บาท (คนขับไม่จ่าย)
          </p>
          <p style={{ margin: 0 }}>
            <strong>รถส่วนตัว</strong> หาร 4 คน (รวมคนขับ): A {thb(privA?.amountThb ?? 0)} · B{' '}
            {thb(privB?.amountThb ?? 0)} · C {thb(privC?.amountThb ?? 0)} · คนขับ {thb(privDriver?.amountThb ?? 0)} รวม{' '}
            {thb(privateExample.totalThb)} บาท
          </p>
          <p className="muted" style={{ margin: 0 }}>
            เศษสตางค์: {ROUND_KM} กม. หาร 3 คน = {thb(roundExample.mainFareThb)} บาท → A {thb(roundA?.amountThb ?? 0)}{' '}
            · B {thb(roundB?.amountThb ?? 0)} · C {thb(roundC?.amountThb ?? 0)}
          </p>
        </article>
      </section>
    </main>
  );
}
