#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "================================================"
echo "  ShelfAware – Project Setup"
echo "================================================"
echo ""

# 1. Check / install XcodeGen
if ! command -v xcodegen &>/dev/null; then
    echo "XcodeGen not found. Installing via Homebrew…"
    if ! command -v brew &>/dev/null; then
        echo "Error: Homebrew is required. Install it from https://brew.sh first."
        exit 1
    fi
    brew install xcodegen
else
    echo "✓ XcodeGen found: $(xcodegen --version 2>/dev/null || echo 'installed')"
fi

echo ""

# 2. Generate the Xcode project
echo "Generating ShelfAware.xcodeproj…"
xcodegen generate --spec project.yml --project .

echo ""
echo "✓ Project generated successfully."
echo ""

# 3. Remind the user about Secrets.plist
if [ -f "ShelfAware/Secrets.plist" ]; then
    echo "⚠  Secrets.plist is present."
    echo "   Make sure it is listed in your .gitignore so API keys are NOT committed."
else
    echo "⚠  ShelfAware/Secrets.plist not found."
    echo "   Create it with ANTHROPIC_API_KEY and GOOGLE_BOOKS_API_KEY before building."
fi

echo ""

# 4. Open the project in Xcode
echo "Opening ShelfAware.xcodeproj in Xcode…"
open ShelfAware.xcodeproj

echo ""
echo "================================================"
echo "  Setup complete! Happy coding."
echo "================================================"
