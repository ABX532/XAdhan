import asyncio
from datetime import date, datetime, timedelta
import json
from pathlib import Path
import queue
import signal
import sys
import threading
from desktop_notifier import Button, DesktopNotifier, Icon
from PIL import Image
import pygame
import pystray
import requests

BASE_DIR = Path(__file__).resolve().parent
CACHE_FILE = BASE_DIR / "salah_cache.json"
ADHAN_FILE = BASE_DIR / "adhan.mp3"
ICON_FILE = BASE_DIR / "XAdhanIcon.png"

METHOD_BY_COUNTRY = {
    "TN": 18,  # Tunisia
    "SA": 4,   # Umm Al-Qura, Makkah
    "EG": 5,   # Egyptian General Authority
    "US": 2,   # ISNA
    "CA": 2,   # ISNA
    "PK": 1,   # University of Islamic Sciences, Karachi
    "TR": 13,  # Diyanet, Turkey
    "AE": 16,  # Dubai
}

PRAYERS = ("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")


class AppController:
  def __init__(self) -> None:
    self.loop: asyncio.AbstractEventLoop | None = None
    self.stop_event: asyncio.Event | None = None
    self.shutdown_event = threading.Event()
    self.audio_lock = threading.Lock()
    self.mixer_ready = False
    self.force_refresh = threading.Event()
    self.tray_icon: pystray.Icon | None = None
    self.alert_queue: queue.Queue[str] = queue.Queue()

  def init_mixer(self) -> bool:
    with self.audio_lock:
      if self.mixer_ready:
        return True
      try:
        pygame.mixer.init()
        self.mixer_ready = True
        return True
      except Exception as exc:
        print(f"[audio init error] {exc}", file=sys.stderr)
        return False

  def play_adhan(self) -> None:
    if not self.init_mixer() or not ADHAN_FILE.exists():
      print(f"[audio missing] {ADHAN_FILE}", file=sys.stderr)
      return
    with self.audio_lock:
      try:
        pygame.mixer.music.load(str(ADHAN_FILE))
        pygame.mixer.music.play()
      except Exception as exc:
        print(f"[audio play error] {exc}", file=sys.stderr)

  def stop_adhan(self) -> None:
    with self.audio_lock:
      if self.mixer_ready:
        try:
          if pygame.mixer.music.get_busy():
            pygame.mixer.music.stop()
        except Exception as exc:
          print(f"[audio stop error] {exc}", file=sys.stderr)
    if self.loop and self.stop_event:
      self.loop.call_soon_threadsafe(self.stop_event.set)

  def trigger_test(self) -> None:
    self.alert_queue.put("Test")

  def refresh_cache(self) -> None:
    self.force_refresh.set()

  def quit_app(self) -> None:
    self.stop_adhan()
    self.shutdown_event.set()
    if self.loop:
      self.loop.call_soon_threadsafe(lambda: None)
    if self.tray_icon:
      self.tray_icon.stop()


APP = AppController()


def detect_location() -> dict:
  providers = [
      (
          "https://ipapi.co/json/",
          lambda d: {
              "city": d.get("city") or "Unknown",
              "country": d.get("country_name") or "Unknown",
              "country_code": (d.get("country_code") or "").upper(),
              "lat": d["latitude"],
              "lon": d["longitude"],
              "tz": d.get("timezone") or "UTC",
          },
      ),
      (
          "http://ip-api.com/json/",
          lambda d: {
              "city": d.get("city") or "Unknown",
              "country": d.get("country") or "Unknown",
              "country_code": (d.get("countryCode") or "").upper(),
              "lat": d["lat"],
              "lon": d["lon"],
              "tz": d.get("timezone") or "UTC",
          },
      ),
  ]

  for url, parse in providers:
    try:
      resp = requests.get(url, timeout=5)
      resp.raise_for_status()
      data = resp.json()
      loc = parse(data)
      if loc["lat"] is not None and loc["lon"] is not None:
        return loc
    except (requests.RequestException, KeyError, TypeError, ValueError):
      continue

  raise RuntimeError("Could not auto-detect PC location from IP providers.")


def load_cached_timings(today_str: str) -> dict | None:
  if not CACHE_FILE.exists():
    return None
  try:
    cached = json.loads(CACHE_FILE.read_text(encoding="utf-8"))
    if cached.get("date") == today_str:
      return cached
  except (json.JSONDecodeError, OSError):
    return None
  return None


def get_salah_times(use_cache: bool = True) -> dict:
  today_str = date.today().strftime("%d-%m-%Y")

  if use_cache:
    cached = load_cached_timings(today_str)
    if cached:
      return cached

  loc = detect_location()
  method = METHOD_BY_COUNTRY.get(loc["country_code"], 3)

  params = {
      "latitude": loc["lat"],
      "longitude": loc["lon"],
      "method": method,
      "timezonestring": loc["tz"],
  }
  resp = requests.get(
      f"https://api.aladhan.com/v1/timings/{today_str}",
      params=params,
      timeout=10,
  )
  resp.raise_for_status()
  payload = resp.json()

  result = {
      "date": today_str,
      "location": f"{loc['city']}, {loc['country']}",
      "method_id": method,
      "timezone": loc["tz"],
      "timings": payload["data"]["timings"],
  }

  try:
    CACHE_FILE.write_text(json.dumps(result, indent=2), encoding="utf-8")
  except OSError:
    pass

  return result


def NextSalat(data: dict) -> None:
  now = datetime.now()
  next_prayer = None
  remaining = None

  for name in PRAYERS:
    time_str = data["timings"].get(name)
    if not time_str:
      continue
    hour, minute = map(int, time_str.split(":")[:2])
    prayer_dt = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
    if now < prayer_dt:
      next_prayer = name
      remaining = prayer_dt - now
      break

  if next_prayer is None:
    hour, minute = map(int, data["timings"]["Fajr"].split(":")[:2])
    prayer_dt = (now + timedelta(days=1)).replace(
        hour=hour, minute=minute, second=0, microsecond=0
    )
    next_prayer = "Fajr"
    remaining = prayer_dt - now

  total_seconds = int(remaining.total_seconds())
  hours, remainder = divmod(total_seconds, 3600)
  minutes = remainder // 60
  print(
      f"\033[1;32mNext Salat is {next_prayer}, "
      f"Remaining time: {hours:02d}h {minutes:02d}m\033[0m"
  )
  print("\033[0;32mThe App Will Notify You When It's Time For Prayer\033[0m")
  print("\033[3;33mIf You Want To Close The App. Press Quit XADHAN in Activites Bar\033[0m")


def print_banner(data: dict) -> None:
  print("""\033[0;32m
  ██╗  ██╗ █████╗ ██████╗ ██╗  ██╗ █████╗ ███╗   ██╗
  ╚██╗██╔╝██╔══██╗██╔══██╗██║  ██║██╔══██╗████╗  ██║
   ╚███╔╝ ███████║██║  ██║███████║███████║██╔██╗ ██║
   ██╔██╗ ██╔══██║██║  ██║██╔══██║██╔══██║██║╚██╗██║
  ██╔╝ ██╗██║  ██║██████╔╝██║  ██║██║  ██║██║ ╚████║
  ╚═╝  ╚═╝╚═╝  ╚═╝╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═══╝ By ABX
     \033[0m""")
  print("===============================================================")
  print(f"\033[0;34mDate:\033[0m     {data['date']}")
  print(f"\033[0;33mLocation:\033[0m {data['location']} ({data['timezone']})")
  print(f"\033[0;31mTime:\033[0m     {datetime.now().strftime('%H:%M')}")
  print("===============================================================")
  print("")
  print("\033[0;35mSalat Times Right Now:\033[0m")
  for prayer in ("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"):
    print(f"{prayer:<8} {data['timings'].get(prayer)}")
  print("")


async def send_adhan_alert(prayer_name: str, notifier: DesktopNotifier) -> None:
  APP.stop_event = asyncio.Event()
  APP.play_adhan()

  await notifier.send(
      title=f"{prayer_name} Time",
      message=f"It's time for {prayer_name} Salat",
      timeout=0,
      buttons=[Button(title="Stop Adhan", on_pressed=APP.stop_adhan)],
      on_dismissed=APP.stop_adhan,
  )

  while not APP.stop_event.is_set():
    with APP.audio_lock:
      busy = APP.mixer_ready and pygame.mixer.music.get_busy()
    if ADHAN_FILE.exists() and not busy:
      break
    await asyncio.sleep(0.5)


async def worker_loop() -> None:
  APP.loop = asyncio.get_running_loop()
  icon = Icon(uri=ICON_FILE.resolve().as_uri()) if ICON_FILE.exists() else None
  notifier = DesktopNotifier(app_name="XADHAN", app_icon=icon)
  last_notified = None

  while not APP.shutdown_event.is_set():
    try:
      while not APP.alert_queue.empty():
        test_name = APP.alert_queue.get_nowait()
        await send_adhan_alert(test_name, notifier)

      force = APP.force_refresh.is_set()
      if force:
        APP.force_refresh.clear()
      data = get_salah_times(use_cache=not force)

      now = datetime.now()
      today_key = now.strftime("%Y-%m-%d")

      for name in PRAYERS:
        time_str = data["timings"].get(name)
        if not time_str:
          continue
        hour, minute = map(int, time_str.split(":")[:2])
        key = (today_key, name)
        if hour == now.hour and minute == now.minute and last_notified != key:
          await send_adhan_alert(name, notifier)
          last_notified = key
          break
    except Exception as exc:
      print(f"[loop error] {exc}", file=sys.stderr)

    # Sleep in short slices so tray actions feel snappy
    for _ in range(60):
      if APP.shutdown_event.is_set() or not APP.alert_queue.empty() or APP.force_refresh.is_set():
        break
      await asyncio.sleep(0.5)

  with APP.audio_lock:
    if APP.mixer_ready:
      pygame.mixer.quit()


def start_tray() -> None:
  img = Image.open(ICON_FILE) if ICON_FILE.exists() else Image.new("RGBA", (64, 64), (16, 120, 72, 255))
  menu = pystray.Menu(
      pystray.MenuItem("Stop Adhan", lambda icon, item: APP.stop_adhan()),
      pystray.MenuItem("Test Adhan", lambda icon, item: APP.trigger_test()),
      pystray.MenuItem("Refresh Times", lambda icon, item: APP.refresh_cache()),
      pystray.Menu.SEPARATOR,
      pystray.MenuItem("Quit XADHAN", lambda icon, item: APP.quit_app()),
  )
  tray = pystray.Icon("XADHAN", img, "XADHAN — Salah Notifier", menu)
  APP.tray_icon = tray
  tray.run()


def handle_sig(signum, frame) -> None:
  APP.quit_app()


if __name__ == "__main__":
  signal.signal(signal.SIGINT, handle_sig)
  signal.signal(signal.SIGTERM, handle_sig)

  data = get_salah_times()
  print_banner(data)
  NextSalat(data)

  bg_thread = threading.Thread(target=lambda: asyncio.run(worker_loop()), daemon=True)
  bg_thread.start()

  try:
    start_tray()
  finally:
    APP.quit_app()
    bg_thread.join(timeout=3)
