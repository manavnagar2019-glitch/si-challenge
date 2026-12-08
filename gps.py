"""
Spot-it GPS reader (Manav's branch).

Reads the GPS coordinates from a photo's EXIF data (iPhone HEIC or JPEG),
prints them and stores them in the variable `coordinates` as (lat, lon).
Graffiti and litter reports both need a location.

Install first:  pip install pillow pillow-heif
Run:            python3 gps.py photo.heic   (pass the image path)
                python3 gps.py              (asks you to type the path)
"""

import math
import sys
from PIL import Image, ExifTags
from pillow_heif import register_heif_opener

register_heif_opener()  # lets Pillow open .heic / .heif files

GPS_IFD = 0x8825  # EXIF tag that holds the GPS data


def to_degrees(dms):
    """Convert (degrees, minutes, seconds) to a decimal number."""
    d, m, s = (float(x) for x in dms)
    return d + m / 60 + s / 3600


def get_coordinates(path):
    """Return (latitude, longitude) as decimal degrees, or None if the image has no GPS data."""
    with Image.open(path) as img:
        gps_raw = img.getexif().get_ifd(GPS_IFD)

    if not gps_raw:
        return None

    gps = {ExifTags.GPSTAGS.get(k, k): v for k, v in gps_raw.items()}
    if "GPSLatitude" not in gps or "GPSLongitude" not in gps:
        return None

    try:
        lat = to_degrees(gps["GPSLatitude"])
        lon = to_degrees(gps["GPSLongitude"])
    except (TypeError, ValueError, OverflowError):
        return None

    if not math.isfinite(lat) or not math.isfinite(lon):
        return None

    lat_ref = gps.get("GPSLatitudeRef")
    lon_ref = gps.get("GPSLongitudeRef")
    if isinstance(lat_ref, bytes):
        lat_ref = lat_ref.decode("ascii", errors="ignore")
    if isinstance(lon_ref, bytes):
        lon_ref = lon_ref.decode("ascii", errors="ignore")
    if isinstance(lat_ref, str):
        lat_ref = lat_ref.strip().strip("\x00")
    if isinstance(lon_ref, str):
        lon_ref = lon_ref.strip().strip("\x00")

    if lat_ref == "S":
        lat = -lat
    if lon_ref == "W":
        lon = -lon

    if abs(lat) > 90 or abs(lon) > 180:
        return None

    return lat, lon


def choose_file():
    """Ask for the image path in the terminal (no GUI needed)."""
    return input("Path to your photo (e.g. photo.heic): ").strip().strip('"')


if __name__ == "__main__":
    path = sys.argv[1] if len(sys.argv) > 1 else choose_file()
    if not path:
        sys.exit("No file selected.")

    try:
        coordinates = get_coordinates(path)  # <-- stored here as (lat, lon)
    except (OSError, ValueError) as exc:
        sys.exit(f"Could not read image: {exc}")

    if coordinates is None:
        print("No GPS data found in this image (location may have been stripped or turned off).")
    else:
        latitude, longitude = coordinates
        print(f"Latitude:  {latitude:.6f}")
        print(f"Longitude: {longitude:.6f}")
        print(f"coordinates = {coordinates}")
