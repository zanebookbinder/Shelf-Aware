/// Field names match the iOS app's GoogleBooksMetadata so the client mapping
/// is one-to-one.
export interface BookMetadata {
  title: string;
  author: string;
  isbn?: string;
  coverImageURL?: string;
  summary?: string;
  genres?: string[];
  averageRating?: number;
  ratingsCount?: number;
  pageCount?: number;
  publishedDate?: string;
  googleBooksID?: string;
  hardcoverSlug?: string;
  moods?: string[];
  seriesName?: string;
}

const STOPWORDS = new Set(["the", "a", "an", "of", "and", "in", "to", "memoir"]);

export function tokens(s: string): Set<string> {
  return new Set(
    s
      .toLowerCase()
      .split(/[^a-z0-9]+/)
      .filter((t) => t.length >= 2 && !STOPWORDS.has(t))
  );
}

export function intersects(a: Set<string>, b: Set<string>): boolean {
  for (const x of a) if (b.has(x)) return true;
  return false;
}

export function isSubset(a: Set<string>, b: Set<string>): boolean {
  for (const x of a) if (!b.has(x)) return false;
  return true;
}

const DERIVATIVE_PHRASES = [
  "summary of", "summary -", "summary and analysis", "workbook for",
  "workbook of", "analysis of", "study guide", "key takeaways",
  "lessons from the book", "conversations on", "sidekick to", "companion to",
  "books collection", "collection set", "book set", "boxed set", "free book by",
];

export function isDerivative(candidateTitle: string, spineTitle: string): boolean {
  const hit = candidateTitle.toLowerCase();
  const spine = spineTitle.toLowerCase();
  return DERIVATIVE_PHRASES.some((p) => hit.includes(p) && !spine.includes(p));
}
