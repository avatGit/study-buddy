import { describe, expect, it } from 'vitest';
import { subjectIdsInputSchema } from '../src/modules/tutors/tutor.schemas.js';

const subjectIds = Array.from({ length: 6 }, (_, index) =>
  (index + 1).toString(16).padStart(24, '0'),
);

describe('tutor subject selection validation', () => {
  it('accepts at most five catalog subjects', () => {
    expect(subjectIdsInputSchema.safeParse({ subjectIds: subjectIds.slice(0, 5) }).success).toBe(true);
    expect(subjectIdsInputSchema.safeParse({ subjectIds }).success).toBe(false);
  });

  it('applies the same maximum to catalog and custom subjects combined', () => {
    expect(
      subjectIdsInputSchema.safeParse({
        subjectIds: subjectIds.slice(0, 4),
        customSubjects: ['Academic writing'],
      }).success,
    ).toBe(true);
    expect(
      subjectIdsInputSchema.safeParse({
        subjectIds: subjectIds.slice(0, 5),
        customSubjects: ['Academic writing'],
      }).success,
    ).toBe(false);
  });

  it('rejects empty and duplicate custom subjects after normalization', () => {
    expect(
      subjectIdsInputSchema.safeParse({ subjectIds: [], customSubjects: ['   '] }).success,
    ).toBe(false);
    expect(
      subjectIdsInputSchema.safeParse({
        subjectIds: [],
        customSubjects: ['Academic   Writing', ' academic writing '],
      }).success,
    ).toBe(false);
  });
});
