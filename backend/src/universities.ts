export const UNIVERSITIES = [
  'Riphah International University',
  'Allama Iqbal University',
  'NUST',
  'CUST',
  'NUTECH',
] as const;

export type University = (typeof UNIVERSITIES)[number];

export function isUniversity(value: string): value is University {
  return (UNIVERSITIES as readonly string[]).includes(value);
}
