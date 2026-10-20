import assert from 'node:assert/strict';
import { test } from 'node:test';

import { maskCardNumbers } from '../src/mask.ts';

test('Luhn-valid card numbers keep only their last four digits', () => {
  assert.equal(maskCardNumbers('card 4111111111111111 ok'), 'card ************1111 ok');
  assert.equal(maskCardNumbers('5555 5555 5555 4444'), '**** **** **** 4444');
  assert.equal(maskCardNumbers('3782-822463-10005'), '****-******-*0005');
});

test('other numbers are left alone', () => {
  assert.equal(maskCardNumbers('SYN-0012345678901'), 'SYN-0012345678901'); // fails Luhn
  assert.equal(maskCardNumbers('phone 555-0142, SSN 987-65-4321'), 'phone 555-0142, SSN 987-65-4321');
  assert.equal(maskCardNumbers('year 2026, invoice 12345'), 'year 2026, invoice 12345');
});
