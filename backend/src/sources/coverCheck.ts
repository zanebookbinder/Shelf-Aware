/// Port of the iOS cover screening. Google Books returns thumbnail URLs even
/// for volumes with no real cover; the content server then serves a generic
/// "image not available" JPEG with HTTP 200, and no API field reveals the
/// difference. The reliable tells are in the image itself:
/// - the placeholder is ~9 KB at 575×750 (≈0.02 bytes/pixel); real covers at
///   that size are 10–20× denser
/// - some coverless volumes serve a degenerate wide strip (e.g. 575×92)
export type CoverVerdict = "real" | "fake" | "unknown";

export async function coverVerdict(url: string | undefined): Promise<CoverVerdict> {
  if (!url || !url.includes("books.google.com")) return "real"; // non-Google sources are trusted

  for (let attempt = 1; attempt <= 2; attempt++) {
    const response = await fetch(url).catch(() => null);
    if (!response || !response.ok) {
      if (attempt === 1) {
        await new Promise((r) => setTimeout(r, 400));
        continue;
      }
      return "unknown";
    }

    const bytes = Buffer.from(await response.arrayBuffer());
    const dims = imageDimensions(bytes);
    if (!dims) return "fake"; // not a decodable image

    const { width, height } = dims;
    if (width <= 0 || height <= 0) return "fake";
    if (height / width < 0.8) return "fake"; // wide strip, not a book cover

    const pixels = width * height;
    if (pixels >= 100_000 && bytes.length / pixels < 0.05) return "fake";
    return "real";
  }
  return "unknown";
}

/// Minimal JPEG (SOF marker) and PNG (IHDR) dimension parser — enough for
/// Google Books content-server output without an image library.
function imageDimensions(buf: Buffer): { width: number; height: number } | null {
  // PNG: 8-byte signature, IHDR starts at offset 16
  if (buf.length > 24 && buf[0] === 0x89 && buf[1] === 0x50) {
    return { width: buf.readUInt32BE(16), height: buf.readUInt32BE(20) };
  }
  // JPEG: walk segments for a Start-Of-Frame marker
  if (buf.length > 4 && buf[0] === 0xff && buf[1] === 0xd8) {
    let offset = 2;
    while (offset + 9 < buf.length) {
      if (buf[offset] !== 0xff) {
        offset++;
        continue;
      }
      const marker = buf[offset + 1];
      if (marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc) {
        return {
          height: buf.readUInt16BE(offset + 5),
          width: buf.readUInt16BE(offset + 7),
        };
      }
      const length = buf.readUInt16BE(offset + 2);
      offset += 2 + length;
    }
  }
  return null;
}
