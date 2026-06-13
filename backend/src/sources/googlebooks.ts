import { getSecret } from "../ssm";
import { BookMetadata, isDerivative } from "./types";

/// Port of the iOS GoogleBooksService lookup. Used as the full fallback when
/// Hardcover misses, and as the cover backup when Hardcover has no image.
export async function googleBooksLookup(
  title: string,
  author: string | null
): Promise<BookMetadata | null> {
  if (!title) return null;
  const apiKey = await getSecret("google-books-key");

  // Build q manually: URLSearchParams would encode the ":" in "intitle:",
  // which Google Books does not recognise.
  let q = `intitle:${encodeURIComponent(title)}`;
  if (author) q += `+inauthor:${encodeURIComponent(author)}`;
  const url = `https://www.googleapis.com/books/v1/volumes?q=${q}&key=${apiKey}&maxResults=1`;

  const response = await fetch(url);
  if (!response.ok) return null;
  const data: any = await response.json().catch(() => null);
  const item = data?.items?.[0];
  if (!item) return null;

  const info = item.volumeInfo ?? {};

  // Google's top match is sometimes a study-guide knockoff.
  if (info.title && isDerivative(info.title, title)) return null;

  const identifiers: any[] = info.industryIdentifiers ?? [];
  const isbn =
    identifiers.find((i) => i.type === "ISBN_13")?.identifier ??
    identifiers.find((i) => i.type === "ISBN_10")?.identifier;

  const thumbnail: string | undefined = (
    info.imageLinks?.thumbnail ?? info.imageLinks?.smallThumbnail
  )
    ?.replace("http://", "https://")
    ?.replace("&edge=curl", "")
    ?.replace("zoom=1", "zoom=3");

  return {
    title: info.title ?? title,
    author: info.authors?.join(", ") ?? author ?? "",
    isbn,
    coverImageURL: thumbnail,
    summary: info.description ?? undefined,
    genres: info.categories ?? [],
    averageRating: info.averageRating ?? undefined,
    ratingsCount: info.ratingsCount ?? undefined,
    pageCount: info.pageCount ?? undefined,
    publishedDate: info.publishedDate ?? undefined,
    googleBooksID: item.id ?? undefined,
  };
}
