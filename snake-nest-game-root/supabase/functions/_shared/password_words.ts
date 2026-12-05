// Each entry is deliberately unique and familiar. Two independent uniformly
// chosen words provide only 10 bits; server-side throttling is mandatory.
export const adjectives = [
  'blue', 'bright', 'calm', 'clever', 'cozy', 'cool', 'cute', 'dreamy',
  'eager', 'fair', 'fancy', 'fast', 'friendly', 'funny', 'gentle', 'golden',
  'happy', 'jolly', 'kind', 'lazy', 'little', 'lucky', 'magic', 'merry',
  'quiet', 'retro', 'shiny', 'silly', 'sleepy', 'sunny', 'sweet', 'tiny',
] as const;
export const nouns = [
  'apple', 'bear', 'bird', 'boat', 'book', 'bunny', 'cake', 'cat',
  'chair', 'cloud', 'coin', 'cookie', 'cup', 'dog', 'duck', 'fish',
  'flower', 'fork', 'fox', 'frog', 'guitar', 'hat', 'horse', 'key',
  'kite', 'lamp', 'laptop', 'lemon', 'moon', 'mouse', 'star', 'turtle',
] as const;

// With 32 words in each list, masking independent random bytes gives a uniform
// selection without modulo bias. The random source must be cryptographic.
export function generatePassword(random: Crypto = crypto): string {
  const bytes = random.getRandomValues(new Uint8Array(2));
  return `${adjectives[bytes[0] & 31]}_${nouns[bytes[1] & 31]}`;
}
