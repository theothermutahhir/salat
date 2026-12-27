#!/usr/bin/env python3
"""Writes the three pages of salah.mutahhir.dev into public/. Run after editing."""
from pathlib import Path

ISSUES = "https://github.com/theothermutahhir/salat/issues"
PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<link rel="icon" href="/icon.png">
<link rel="stylesheet" href="/style.css">
</head>
<body>
<header><a class="home" href="/"><img src="/icon.png" alt="">Salah for the Distracted</a><a href="/privacy">Privacy</a><a href="/support">Support</a></header>
<main{kind}>
{body}
</main>
<footer>Salah for the Distracted is <a href="https://github.com/theothermutahhir/salat">open source</a>.</footer>
</body>
</html>
"""

def band(prayer, heading, text, picture):
    return f"""<section class="{prayer}"><canvas data-prayer="{prayer}" aria-hidden="true"></canvas><div class="in">
<div class="words">{heading}
{text}</div>
{picture}
</div></section>"""


def phone(name, alt):
    return f'<div class="phone"><img src="/{name}.webp" width="880" height="1912" alt="{alt}"></div>'


HOME = "\n".join([
    band("asr", "<h1>Know when prayer time is running out</h1>",
         "<p>Most prayer apps tell you when a prayer begins. I'd think \"in five minutes\", and then it was gone. I wanted an app that tells me when the time is nearly up.</p>\n<p>Salah for the Distracted shows how long you have left, and reminds you before a prayer ends.</p>\n<p class=\"soon\">Coming soon to iPhone, iPad and Apple Watch</p>",
         phone("iphone-asr", "The Today screen with Asr open, the time left, and a button to mark it prayed")),
    band("maghrib", "<h2>Free, with no ads and nothing to distract you</h2>",
         "<p>An app for people who get distracted shouldn't add to it. There is nothing to buy, no ads, no feed and no account to make. You open it, see your day, and get back to it.</p>",
         phone("iphone-maghrib", "The Today screen in the evening, with the day's prayers on a timeline")),
    band("isha", "<h2>Know how many prayers you have to make up</h2>",
         "<p>I wanted a number I could trust. That's why you tell the app when you've prayed: one tap in the app, on the reminder or on your Watch. Whatever you miss is kept in a list, so you don't have to remember it.</p>",
         phone("iphone-missed", "The list of missed prayers, each with a button to mark it made up")),
    band("fajr", "<h2>Make them up, and don't miss the next one</h2>",
         "<p>Pray one you owe, mark it made up, and watch the list get shorter. Meanwhile, the reminders help you catch today's prayers in time.</p>\n<p>Going away or unwell? Pause for a few days and nothing counts as missed.</p>",
         phone("iphone-isha", "The Today screen at night, with Isha open")),
    band("dhuhr", "<h2>Building the habit is hard, so bring your people</h2>",
         "<p>Invite family and friends with a link, and keep each other accountable right in the app. You see each other's prayers for the day and how many you've prayed in a row.</p>",
         phone("iphone-circle", "The Family and friends card, showing each person's prayers for the day")),
    """<div class="rest"><div><h2>On your iPhone, iPad and Apple Watch</h2>
<p>Keep the time left in view with a widget or a watch face complication. iCloud keeps your devices in step.</p>
<p>Prayer times follow the city you choose, with six calculation methods and Standard or Hanafi Asr.</p></div>
<div class="devices"><div class="pad"><img src="/ipad-asr.webp" width="1200" height="1600" alt="The Today screen on iPad, with the timeline beside past days"></div>
<div class="watch"><img src="/watch-asr.webp" width="416" height="496" alt="The Apple Watch app with Asr open"></div></div></div>
<script type="module">import { drawAll } from "/pattern.js"; drawAll({ zoom: 1.35 });</script>""",
])

PRIVACY = """<h1>Privacy policy</h1>
<p class="muted">Effective 27 December 2026</p>
<p>Salah for the Distracted has no accounts, ads, analytics or tracking. We run no server for the app, and we do not receive your prayer log, your location or your name.</p>

<h2>What the app keeps</h2>
<p>Your chosen city and its coordinates, your settings, your prayer log, any pauses, and the name you enter are stored on your device. If you use iCloud, they are also kept in your own iCloud account so that your iPhone, iPad and Apple Watch match.</p>

<h2>Location</h2>
<p>Location is optional. If you allow it, the app uses your approximate location while it is open to suggest your city and to tell you when you may be somewhere else. It also uses your device's compass to show the qibla.</p>
<p>To turn a location into a city name, or to find a city you search for, the app asks Apple's geocoding service. Apple receives that location or search. If you pick the suggested city, its coordinates are saved with your settings as described above. You can turn location off in the Settings app and choose a city yourself.</p>

<h2>Circles</h2>
<p>Circles are optional. When you create or join one, these are shared with its members through Apple's iCloud:</p>
<ul>
<li>the name you entered</li>
<li>which of today's five prayers you have marked</li>
<li>how many prayers you have prayed in a row, and your total</li>
</ul>
<p>Anyone who has a circle's link can join it and see this, so send the link only to people you trust. Your location and your full prayer log are never shared with a circle.</p>
<p>Leaving a circle removes your entry from it. Deleting a circle you created removes it for everyone.</p>

<h2>Notifications</h2>
<p>Reminders are scheduled on your device. They do not pass through a server of ours.</p>

<h2>Deleting your data</h2>
<p>Leave or delete your circles first, then delete the app. That removes its data from the device. A copy of your settings and prayer log may remain in your own iCloud account.</p>

<h2>Apple and this website</h2>
<p>Apple handles iCloud and geocoding under <a href="https://www.apple.com/legal/privacy/">its privacy policy</a>. If you choose to share analytics with app developers in your device settings, Apple may give us crash reports and usage statistics that do not identify you. This website sets no cookies of its own. It is hosted by Cloudflare, which processes visitors' IP addresses to deliver and protect it.</p>

<h2>Changes and questions</h2>
<p>If this policy changes, the new version and its date will appear here. For questions, see <a href="/support">Support</a>.</p>"""

SUPPORT = f"""<h1>Support</h1>
<p>Found a problem or have a question? <a href="{ISSUES}">Open an issue on GitHub</a>. Issues are public, so leave out anything personal. It helps to say which device and iOS version you use.</p>

<h2>The prayer times look wrong</h2>
<p>Open Settings in the app and check your city, calculation method and Asr setting. Mosques in the same city can follow different methods, so pick the one that matches yours.</p>

<h2>Reminders do not arrive</h2>
<p>Check that the reminders are on in the app's settings, and that notifications are allowed for Salah in the Settings app. A Focus can also silence them. Open the app now and then so it can schedule the coming days.</p>

<h2>My Watch or iPad does not match my iPhone</h2>
<p>Sign in to the same iCloud account on each device and open the app on each one. iCloud can take a few minutes to catch up.</p>

<h2>Circles are unavailable</h2>
<p>Circles need iCloud. Sign in from the Settings app, then open the app again.</p>

<h2>Leave or delete a circle</h2>
<p>On the Family and friends card, tap Manage, then Leave circle or Delete circle. Deleting a circle you created removes it for everyone.</p>"""

public = Path(__file__).parent / "public"
for path, title, description, body in [
    ("index.html", "Salah for the Distracted", "A free prayer app that tells you when prayer time is running out, for iPhone, iPad and Apple Watch.", HOME),
    ("privacy/index.html", "Privacy policy: Salah for the Distracted", "What Salah for the Distracted stores and shares.", PRIVACY),
    ("support/index.html", "Support: Salah for the Distracted", "Help with Salah for the Distracted.", SUPPORT),
]:
    (public / path).write_text(PAGE.format(title=title, description=description, body=body,
                                             kind=' class="day"' if path == "index.html" else ""))
