import { BookMetadata, tokens } from "./types";

/// Port of the iOS OpenLibraryService: consulted only to fill fields the
/// earlier sources left empty — their data always wins where present.
export async function openLibraryFillGaps(
  metadata: BookMetadata,
  title: string,
  author: string | null
): Promise<BookMetadata> {
  if (!title || !hasGaps(metadata)) return metadata;

  const doc = await search(title, author);
  if (!doc || !titlesRoughlyMatch(title, doc.title)) return metadata;

  let summary = metadata.summary;
  if (!summary && doc.key) {
    summary = (await workDescription(doc.key)) ?? undefined;
  }

  const isbns: string[] = doc.isbn ?? [];
  const genres: string[] = (doc.subject ?? [])
    .filter((s: string) => s.length <= 30 && !s.includes(":") && !s.includes("="))
    .slice(0, 3);

  return {
    ...metadata,
    author: metadata.author || doc.author_name?.[0] || "",
    isbn: metadata.isbn ?? isbns.find((i) => i.length === 13) ?? isbns[0],
    coverImageURL:
      metadata.coverImageURL ??
      (doc.cover_i ? `https://covers.openlibrary.org/b/id/${doc.cover_i}-L.jpg` : undefined),
    summary,
    genres: metadata.genres?.length ? metadata.genres : genres,
    averageRating: metadata.averageRating ?? doc.ratings_average ?? undefined,
    ratingsCount: metadata.ratingsCount ?? doc.ratings_count ?? undefined,
    pageCount: metadata.pageCount ?? doc.number_of_pages_median ?? undefined,
    publishedDate:
      metadata.publishedDate ??
      (doc.first_publish_year != null ? String(doc.first_publish_year) : undefined),
  };
}

function hasGaps(m: BookMetadata): boolean {
  return (
    !m.coverImageURL || !m.summary || m.averageRating == null ||
    m.pageCount == null || !m.isbn || !(m.genres?.length) || !m.publishedDate
  );
}

async function search(title: string, author: string | null): Promise<any | null> {
  const params = new URLSearchParams({
    title,
    limit: "1",
    fields:
      "key,title,author_name,cover_i,isbn,number_of_pages_median,first_publish_year,subject,ratings_average,ratings_count",
  });
  if (author) params.set("author", author);

  const response = await fetch(`https://openlibrary.org/search.json?${params}`, {
    headers: { "user-agent": "ShelfAware-Backend/1.0" },
  }).catch(() => null);
  if (!response?.ok) return null;
  const data: any = await response.json().catch(() => null);
  return data?.docs?.[0] ?? null;
}

/// Open Library encodes work descriptions as a plain string or {type, value}.
async function workDescription(key: string): Promise<string | null> {
  const response = await fetch(`https://openlibrary.org${key}.json`, {
    headers: { "user-agent": "ShelfAware-Backend/1.0" },
  }).catch(() => null);
  if (!response?.ok) return null;
  const work: any = await response.json().catch(() => null);
  const description = work?.description;
  if (typeof description === "string") return description;
  if (typeof description?.value === "string") return description.value;
  return null;
}

function titlesRoughlyMatch(a: string, b: string | undefined): boolean {
  if (!b) return false;
  const ta = tokens(a);
  const tb = tokens(b);
  if (ta.size === 0 || tb.size === 0) return false;
  let overlap = 0;
  for (const t of ta) if (tb.has(t)) overlap++;
  return overlap >= Math.min(ta.size, tb.size) * 0.6;
}
