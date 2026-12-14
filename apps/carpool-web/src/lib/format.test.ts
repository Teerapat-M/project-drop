import { describe, expect, it } from 'vitest';
import { sampleMark, thb } from './format';

describe('sampleMark', () => {
  it('is only for demo/sample data', () => {
    expect(sampleMark(true)).toBe(' · ตัวอย่าง');
    expect(sampleMark(false)).toBe('');
  });
});

describe('thb', () => {
  it('keeps satang (186.67) instead of dropping to 186.66', () => {
    expect(thb(186.67)).toBe('186.67');
    expect(thb(186.66)).toBe('186.66');
    expect(thb(560)).toBe('560');
  });
});
