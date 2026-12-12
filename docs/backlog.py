"""Render the open-order report from the order-level CSV export."""
import csv
from decimal import Decimal
from pathlib import Path
from textwrap import fill

import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle

folder = Path(__file__).resolve().parent
with (folder.parent / "tableau/04_open_orders.csv").open(encoding="utf-8") as source:
    orders = list(csv.DictReader(source))
for row in orders:
    row["open_usd"] = Decimal(row["open_usd"])
    row["units"] = int(row["units"])
assert len({r["purchase_order"] for r in orders}) == len(orders), "Expected one row per PO"


def total(rows):
    return sum(r["open_usd"] for r in rows)


def group_by(field):
    groups = {}
    for row in orders:
        groups.setdefault(row[field], []).append(row)
    return sorted(groups.items(), key=lambda pair: total(pair[1]), reverse=True)


products = group_by("product")
customer, account = group_by("customer")[0]
top = sorted(orders, key=lambda r: r["open_usd"], reverse=True)[:5]
first = min(r["next_follow_up"] for r in orders)
batch = [r for r in orders if r["next_follow_up"] == first]
balance = total(orders)
navy, teal, muted = "#102e45", "#00796f", "#476377"
fig = plt.figure(figsize=(14, 8), facecolor="#eff4f6")
ax = fig.add_axes([0, 0, 1, 1], xlim=(0, 1400), ylim=(800, 0))
ax.axis("off")


def box(x, y, w, h, color):
    ax.add_patch(Rectangle((x, y), w, h, color=color, lw=0))


def label(x, y, text, size=12, color=navy, bold=False, right=False):
    ax.text(x, y, text, fontsize=size, color=color, va="center",
            weight="bold" if bold else "normal", ha="right" if right else "left",
            linespacing=1.45, parse_math=False)


box(0, 0, 1400, 115, navy)
label(38, 30, "ORDER MANAGEMENT     /     OPERATIONS REVIEW", 11, "#89dbd1", True)
label(36, 76, "Open orders and fulfillment priorities", 26, "white", True)
for i, (name, metric) in enumerate([
    ("OPEN ORDERS", len(orders)), ("UNSHIPPED UNITS", sum(r["units"] for r in orders)),
    ("OPEN ORDER VALUE", f"${balance:,.0f}"), ("TOP 5 ORDERS BY VALUE", f"{total(top)/balance:.1%} of total")
]):
    x = 30 + 340*i
    box(x, 136, 320, 95, "white")
    label(x+20, 162, name, 10, muted, True)
    label(x+20, 200, metric, 20, navy, True)

box(30, 252, 825, 520, "white")
label(54, 289, "Open value by product", 16, navy, True)
for i, (product, rows) in enumerate(products):
    y = 345 + i*54
    share = total(rows)/balance
    label(54, y, product, 11)
    box(277, y-10, 320, 20, "#e7eff1")
    box(277, y-10, 320*float(share), 20, [teal, "#547da4"][i % 2])
    label(728, y, f"${total(rows):,.0f}", 12, navy, True, True)
    label(830, y, f"{share:.1%}", 12, muted, True, True)

label(54, 468, "Five largest open orders", 16, navy, True)
label(830, 468, f"${total(top):,.0f} combined", 12, teal, True, True)
for x, name in zip([54, 235, 650, 830], ["PURCHASE ORDER", "CUSTOMER", "UNITS", "OPEN VALUE"]):
    label(x, 511, name, 10, muted, True, x >= 650)
for i, row in enumerate(top):
    y = 550 + 45*i
    if i % 2 == 0:
        box(44, y-21, 797, 42, "#f1f6f7")
    label(54, y, row["purchase_order"], 11)
    label(235, y, row["customer"], 11)
    label(650, y, row["units"], 11, right=True)
    label(830, y, f"${row['open_usd']:,.0f}", 11, navy, True, True)

box(875, 252, 495, 520, "white")
label(900, 289, "Recommended actions", 16, navy, True)
actions = [
    ("Confirm product availability",
     f"{products[0][0]} accounts for {total(products[0][1])/balance:.1%} of open value. Confirm available stock and replenishment timing before promising shipment."),
    ("Update the top customer by value",
     f"{customer} has {len(account)} open orders worth ${total(account):,.0f} ({total(account)/balance:.1%} of total). Send one update covering both orders." if len(account)==2 else
     f"{customer} accounts for ${total(account):,.0f}. Confirm shipment plans for this account."),
    ("Confirm the next shipments",
     f"The next scheduled follow-up covers {len(batch)} orders for {sum(r['units'] for r in batch)} units worth ${total(batch):,.2f}. Confirm ship dates with the supplier.")
]
for i, (heading, detail) in enumerate(actions):
    y = 338 + i*146
    box(900, y-13, 4, 24, teal)
    label(916, y, heading, 13, teal, True)
    label(900, y+66, fill(detail, 49), 11.5)
fig.savefig(folder / "daily-order-worklist.png", dpi=160)
