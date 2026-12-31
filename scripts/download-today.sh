#!/bin/bash
# =============================================================================
# Bing Wallpaper - Download Wallpapers (Today)
# Universal: Linux / macOS / Windows (Git Bash, WSL, Cygwin)
#
# Usage:
#   ./download-today.sh   # Download today's wallpapers (all markets)
# =============================================================================

# Load configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/config.conf" ]; then
    source "$SCRIPT_DIR/config.conf"
fi

# Defaults (always set)
WALLPAPER_DIR="${WALLPAPER_DIR:-docs}"
SAVE_METADATA="${SAVE_METADATA:-true}"
GENERATE_GALLERY="${GENERATE_GALLERY:-true}"
FILENAME_FORMAT="${FILENAME_FORMAT:-}"
[ -z "$FILENAME_FORMAT" ] && FILENAME_FORMAT='bing-{date}.jpg'

# Markets in priority order - focused on those that typically provide distinct wallpapers
MARKETS=(
    "en-US"    # United States
    "en-GB"    # United Kingdom
    "en-CA"    # Canada English
    "en-AU"    # Australia
    "en-IN"    # India
    "it-IT"    # Italy
    "es-ES"    # Spain
    "fr-FR"    # France
    "fr-CA"    # Canada French
    "pt-BR"    # Brazil
    "de-DE"    # Germany
    "ja-JP"    # Japan
    "zh-CN"    # China
)

# Market display names
declare -A MARKET_NAMES
MARKET_NAMES["en-US"]="United States"
MARKET_NAMES["en-GB"]="United Kingdom"
MARKET_NAMES["en-CA"]="Canada (EN)"
MARKET_NAMES["fr-CA"]="Canada (FR)"
MARKET_NAMES["es-ES"]="Spain"
MARKET_NAMES["fr-FR"]="France"
MARKET_NAMES["de-DE"]="Germany"
MARKET_NAMES["it-IT"]="Italy"
MARKET_NAMES["ja-JP"]="Japan"
MARKET_NAMES["zh-CN"]="China"
MARKET_NAMES["pt-BR"]="Brazil"
MARKET_NAMES["en-IN"]="India"
MARKET_NAMES["en-AU"]="Australia"

# Create folder if it doesn't exist
mkdir -p "$WALLPAPER_DIR"

echo "🖼️  Bing Wallpaper - Daily Download (All Markets)"
echo "📁 Destination: $WALLPAPER_DIR"
echo "🌐 Markets: ${#MARKETS[@]} configured"
echo ""

# Extract wallpaper key from bing_url (e.g., "SeattleSunrise" from "OHR.SeattleSunrise_EN-US...")
# or from "id=OHR.SeattleSunrise" parameter style)
extract_key() {
    local url="$1"
    local basename
    basename=$(basename "$url")
    # Pattern 1: OHR.KeyName_MARKET... (capture up to first underscore or non-word boundary)
    if [[ "$basename" =~ OHR\.([^_]+) ]]; then
        echo "${BASH_REMATCH[1]}"
    # Pattern 2: id=OHR.KeyName parameter (capture key after OHR.)
    elif [[ "$url" =~ id=OHR\.([^&]+) ]]; then
        echo "${BASH_REMATCH[1]}"
    else
        # No OHR key found
        echo ""
    fi
}

# Download a single wallpaper from Bing API JSON response
download_from_bing_api() {
    local JSON="$1"
    local market="$2"

    # Extract fields
    local IMG_PATH STARTDATE HASH FULLSTARTDATE COPYRIGHT_FULL TITLE COPYRIGHT
    IMG_PATH=$(echo "$JSON" | jq -r '.images[0].url')
    STARTDATE=$(echo "$JSON" | jq -r '.images[0].startdate')
    HASH=$(echo "$JSON" | jq -r '.images[0].hsh')
    FULLSTARTDATE=$(echo "$JSON" | jq -r '.images[0].fullstartdate')
    COPYRIGHT_FULL=$(echo "$JSON" | jq -r '.images[0].copyright')

    # Extract wallpaper key first (needed for fallback title)
    local WALLPAPER_KEY
    WALLPAPER_KEY=$(extract_key "$IMG_PATH")

    # Extract copyright and title
    local REGEX='^(.*)\(([^)]+)\)$'
    if [[ "$COPYRIGHT_FULL" =~ $REGEX ]]; then
        TITLE="${BASH_REMATCH[1]}"
        TITLE="${TITLE% }"
        COPYRIGHT="${BASH_REMATCH[2]}"
    else
        # Parsing failed: use key as title, full string as copyright
        TITLE=""
        COPYRIGHT="$COPYRIGHT_FULL"
    fi

    if [ -z "$IMG_PATH" ]; then
        echo "   ❌ Unable to extract image URL"
        return 1
    fi

    echo "   Key: $WALLPAPER_KEY"

    # Check if this wallpaper was already downloaded from a higher-priority market
    if [ -n "${DOWNLOADED_KEYS[$WALLPAPER_KEY]+x}" ]; then
        echo "   ⏭️  Skipped (duplicate of ${DOWNLOADED_KEYS[$WALLPAPER_KEY]})"
        return 2
    fi

    # Build filename - only key, no date (same image may appear on different dates across markets)
    local FILENAME="bing_${WALLPAPER_KEY}.jpg"
    local DEST="$WALLPAPER_DIR/$FILENAME"

    # Skip if file already exists
    if [ -f "$DEST" ]; then
        echo "   ✅ Already present: $STARTDATE - $TITLE"
        echo "      File: $DEST"
        DOWNLOADED_KEYS[$WALLPAPER_KEY]="$market"
        return 0
    fi

    # Build URLs
    local FULL_URL FALLBACK_URL HD_URL
    FULL_URL="https://www.bing.com${IMG_PATH//1920x1080/UHD}"
    FALLBACK_URL="https://www.bing.com${IMG_PATH//1920x1080/3840x2160}"
    HD_URL="https://www.bing.com$IMG_PATH"

    echo "   📥 Download: $STARTDATE"
    echo "      Title: $TITLE"
    echo "      Copyright: $COPYRIGHT"
    echo "      File: $FILENAME"
    echo "      URL (UHD): $FULL_URL"

    # Download function
    local download_and_check
    download_and_check() {
        local url="$1"
        curl -sL "$url" -o "$DEST"
        if [ -s "$DEST" ]; then
            local size=$(stat -c%s "$DEST" 2>/dev/null || stat -f%z "$DEST" 2>/dev/null || echo "0")
            if [ "$size" -gt 51200 ]; then
                return 0
            fi
        fi
        return 1
    }

    # Try UHD first, then 4K, then 1080p
    download_and_check "$FULL_URL"
    if [ $? -ne 0 ]; then
        echo "      ⚠️  UHD not available, trying 4K..."
        rm -f "$DEST" 2>/dev/null
        download_and_check "$FALLBACK_URL"
        if [ $? -ne 0 ]; then
            echo "      ⚠️  4K not available, using 1920x1080..."
            rm -f "$DEST" 2>/dev/null
            download_and_check "$HD_URL"
        fi
    fi

    if [ ! -s "$DEST" ]; then
        echo "   ❌ Download error"
        rm -f "$DEST" 2>/dev/null
        return 1
    fi

    # Add watermark
    if command -v convert &>/dev/null && [ -n "$COPYRIGHT" ]; then
        echo "   🎨 Adding watermark..."

        # Determine watermark title: use key if title is empty (parsing failed) or has non-Latin chars
        local WATERMARK_TITLE="$TITLE"
        if [ -z "$TITLE" ]; then
            WATERMARK_TITLE="$WALLPAPER_KEY"
            echo "   ℹ️  Title parsing failed, using key for watermark"
        elif echo "$TITLE" | grep -qP '[^\x00-\x7F\xC0-\xFF]'; then
            WATERMARK_TITLE="$WALLPAPER_KEY"
            echo "   ℹ️  Title has non-Latin characters, using key for watermark"
        fi

        local IMG_WIDTH FONT_SIZE
        IMG_WIDTH=$(identify -format "%w" "$DEST" 2>/dev/null || echo "3840")
        FONT_SIZE=$((IMG_WIDTH / 100))
        [ "$FONT_SIZE" -lt 6 ] && FONT_SIZE=6

        convert "$DEST" \
            -font DejaVu-Sans \
            -gravity NorthWest \
            -fill "rgba(255,255,255,0.9)" \
            -stroke "rgba(0,0,0,0.5)" \
            -strokewidth 1 \
            -pointsize "$FONT_SIZE" \
            -annotate +$((FONT_SIZE))+$((FONT_SIZE)) "$WATERMARK_TITLE" \
            -gravity SouthEast \
            -annotate +$((FONT_SIZE))+$((FONT_SIZE)) "$COPYRIGHT" \
            "$DEST.tmp" && mv "$DEST.tmp" "$DEST"
        echo "   ✅ Watermark added"
    fi

    # Save metadata
    if [ "$SAVE_METADATA" = "true" ]; then
        cat > "${DEST%.*}.txt" << EOF
Title: $TITLE
Copyright: $COPYRIGHT
Date: $STARTDATE
Full Date: $FULLSTARTDATE
Hash: $HASH
URL: $FULL_URL
Market: $market
Source: Bing Daily Wallpaper
EOF
        echo "   📝 Metadata saved"
    fi

    DOWNLOADED_KEYS[$WALLPAPER_KEY]="$market"
    echo "   ✅ Download complete"
    echo ""
    return 0
}

# Track downloaded keys to avoid duplicates
declare -A DOWNLOADED_KEYS

# Counters
DOWNLOADED=0
SKIPPED=0
ERRORS=0
TOTAL_PROCESSED=0

for market in "${MARKETS[@]}"; do
    API_URL="https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=1&mkt=$market"
    market_name="${MARKET_NAMES[$market]:-$market}"

    echo "🔍 Checking: $market ($market_name) [idx=0]"

    JSON=$(curl -s "$API_URL" 2>/dev/null)

    if [ -z "$JSON" ]; then
        echo "   ⚠️  Error connecting to Bing"
        SKIPPED=$((SKIPPED + 1))
        TOTAL_PROCESSED=$((TOTAL_PROCESSED + 1))
        continue
    fi

    download_from_bing_api "$JSON" "$market"
    local_result=$?

    TOTAL_PROCESSED=$((TOTAL_PROCESSED + 1))

    if [ $local_result -eq 0 ]; then
        DOWNLOADED=$((DOWNLOADED + 1))
    elif [ $local_result -eq 1 ]; then
        ERRORS=$((ERRORS + 1))
    elif [ $local_result -eq 2 ]; then
        SKIPPED=$((SKIPPED + 1))
    fi
done

echo "========================================="
echo "✅ Done: $DOWNLOADED downloaded, $SKIPPED skipped, $ERRORS errors (out of $TOTAL_PROCESSED total)"
echo "========================================="

exit 0
