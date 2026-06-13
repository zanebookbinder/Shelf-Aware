import { getSecret } from "../ssm";
import { BookMetadata, tokens, intersects, isSubset, isDerivative } from "./types";

const ENDPOINT = "https://api.hardcover.app/v1/graphql";

/// Port of the iOS HardcoverService (validated against the live API):
/// tiered search with derivative filtering and popularity-based selection,
/// since Hardcover's own relevance ranking puts knockoffs first.
export async function hardcoverLookup(
  title: string,
  author: string | null
): Promise<BookMetadata | null> {
  if (!title) return null;

  if (author) {
    const tier1 = await searchAndPick(`${title} ${author}`, title, author, true);
    if (tier1) return makeMetadata(tier1);
    const tier2 = await searchAndPick(author, title, author, true);
    if (tier2) return makeMetadata(tier2);
  }
  const tier3 = await searchAndPick(title, title, author, false);
  return tier3 ? makeMetadata(tier3) : null;
}

async function searchAndPick(
  query: string,
  title: string,
  author: string | null,
  requireAuthor: boolean
): Promise<any | null> {
  const hits = await search(query);
  if (!hits) return null;

  const titleTokens = tokens(title);
  const authorTokens = tokens(author ?? "");

  const candidates: { doc: any; users: number; authorMatch: boolean }[] = [];
  for (const hit of hits) {
    const doc = hit?.document;
    const hitTitle: string = doc?.title ?? "";
    if (!doc || !hitTitle) continue;
    if (isDerivative(hitTitle, title)) continue;

    const names: string[] = doc.author_names ?? [];
    const hitAuthorTokens = new Set(names.flatMap((n) => [...tokens(n)]));
    const authorMatch =
      authorTokens.size > 0 && intersects(hitAuthorTokens, authorTokens);
    if (requireAuthor && !authorMatch) continue;

    // A confirmed author makes long subtitles safe; without one, stay strict.
    if (!titleMatches(titleTokens, hitTitle, authorMatch ? 12 : 4)) continue;

    candidates.push({ doc, users: doc.users_count ?? 0, authorMatch });
  }

  candidates.sort((a, b) =>
    a.authorMatch === b.authorMatch
      ? a.users - b.users
      : Number(a.authorMatch) - Number(b.authorMatch)
  );
  return candidates.at(-1)?.doc ?? null;
}

function titleMatches(
  spineTokens: Set<string>,
  candidate: string,
  extraTokenCap: number
): boolean {
  if (spineTokens.size === 0 || candidate.includes(" / ")) return false;
  const candidateTokens = tokens(candidate);
  if (!isSubset(spineTokens, candidateTokens)) return false;
  return candidateTokens.size - spineTokens.size <= extraTokenCap;
}

async function search(query: string): Promise<any[] | null> {
  const token = await getSecret("hardcover-token");

  for (let attempt = 1; attempt <= 2; attempt++) {
    const response = await fetch(ENDPOINT, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${token}`,
        "user-agent": "ShelfAware-Backend/1.0",
      },
      body: JSON.stringify({
        query:
          'query S($q: String!) { search(query: $q, query_type: "Book", per_page: 10) { results } }',
        variables: { q: query },
      }),
    }).catch(() => null);

    if (!response) return null;
    if (response.status === 429 && attempt === 1) {
      await new Promise((r) => setTimeout(r, 2000));
      continue;
    }
    if (!response.ok) return null;

    const data: any = await response.json().catch(() => null);
    return data?.data?.search?.results?.hits ?? null;
  }
  return null;
}

function makeMetadata(doc: any): BookMetadata {
  const isbns: string[] = doc.isbns ?? [];
  const genres: string[] = (doc.genres ?? [])
    .filter((g: string) => g.length <= 30)
    .slice(0, 3);
  const rating: number | undefined = doc.rating > 0 ? doc.rating : undefined;

  // Top few moods, Title-cased (Hardcover mixes "Adventurous" / "mysterious").
  const moods: string[] = ((doc.moods ?? []) as string[])
    .slice(0, 3)
    .map((m) => m.charAt(0).toUpperCase() + m.slice(1).toLowerCase());
  const seriesName: string | undefined = (doc.series_names ?? [])[0] || undefined;

  return {
    title: doc.title ?? "",
    author: (doc.author_names ?? []).join(", "),
    isbn: isbns.find((i) => i.length === 13) ?? isbns[0],
    coverImageURL: doc.image?.url || undefined,
    summary: doc.description || undefined,
    genres,
    averageRating: rating,
    ratingsCount: doc.ratings_count > 0 ? doc.ratings_count : undefined,
    pageCount: doc.pages ?? undefined,
    publishedDate:
      doc.release_date ?? (doc.release_year != null ? String(doc.release_year) : undefined),
    hardcoverSlug: doc.slug ?? undefined,
    moods: moods.length ? moods : undefined,
    seriesName,
  };
}
