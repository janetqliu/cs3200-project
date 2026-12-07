from pathlib import Path

import pandas as pd
import matplotlib.pyplot as plt
from matplotlib import font_manager
from matplotlib.patches import Patch

CHARTS = Path("charts")
CHARTS.mkdir(exist_ok=True)

# ---------------------------------------------------------------
# 1. Data from the query result
# ---------------------------------------------------------------
data = pd.DataFrame({
    "service_name": ["Ballfield Issue", "Broken Park Equipment", "Abandoned Vehicles", "Park Light Outage",
                     "Planting Request", "Pothole", "Utility Contractor Complaints", "Street Light Outage",
                     "Tree or Stump Removal", "Pruning Request"],
    "closed_cases": [280, 1142, 151, 165, 388, 1904, 800, 3550, 1076, 1925],
    "on_time_pct": [20.0, 30.2, 31.1, 35.8, 37.6, 37.7, 42.1, 43.4, 47.4, 49.5],
})

TRASH_ON_TIME = 92.0   # on-time rate for trash & litter cases, from Query 4

# Group each request type so the bars can be colored by kind of job
GROUPS = {
    "Ballfield Issue": "Parks", "Broken Park Equipment": "Parks", "Park Light Outage": "Parks",
    "Planting Request": "Trees", "Tree or Stump Removal": "Trees", "Pruning Request": "Trees",
    "Pothole": "Streets", "Street Light Outage": "Streets",
    "Abandoned Vehicles": "Other", "Utility Contractor Complaints": "Other",
}
COLORS = {"Parks": "#C44E52", "Trees": "#6A994E", "Streets": "#4F6D8A", "Other": "#B8C1CA"}
data["group"] = data["service_name"].map(GROUPS)

# ---------------------------------------------------------------
# 2. Look and feel
# ---------------------------------------------------------------
installed = {f.name for f in font_manager.fontManager.ttflist}
for name in ["Inter", "Arial", "DejaVu Sans"]:
    if name in installed:
        plt.rcParams["font.family"] = name
        break

INK = "#1F2933"     # dark text
MUTED = "#616E7C"   # gray text

# ---------------------------------------------------------------
# 3. Draw the chart
# ---------------------------------------------------------------
d = data.sort_values("on_time_pct", ascending=False)   # lowest on-time rate ends up at the top

fig, ax = plt.subplots(figsize=(12.5, 7.2))
fig.subplots_adjust(left=0.24, right=0.97, top=1 - 0.95 / 7.2, bottom=0.11)

ax.barh(d["service_name"], d["on_time_pct"], color=d["group"].map(COLORS), height=0.68, zorder=3)

# Percent label at the end of each bar
for i, pct in enumerate(d["on_time_pct"]):
    ax.text(pct + 1, i, f"{pct:.1f}%", va="center", fontsize=12, color=INK)

# Line for the trash & litter on-time rate
ax.axvline(TRASH_ON_TIME, color=INK, lw=1.2, ls=(0, (5, 4)), zorder=2)
ax.text(TRASH_ON_TIME - 1, len(d) - 0.45, f"Trash & litter cases: {TRASH_ON_TIME:.0f}% on time",
        ha="right", va="bottom", fontsize=12, color=INK)

# Legend for the colors
handles = [Patch(color=COLORS[g], label=g) for g in ["Parks", "Trees", "Streets", "Other"]]
ax.legend(handles=handles, loc="lower left", bbox_to_anchor=(0.6, 0.02), frameon=False, fontsize=12,
          title="Type of job", title_fontsize=12, labelcolor=INK)

# Axes
ax.set_xlim(0, 100)
ax.set_ylim(-0.6, len(d) + 0.2)
ax.set_xticks([0, 20, 40, 60, 80, 100])
ax.xaxis.set_major_formatter(lambda v, _: f"{v:.0f}%")
ax.set_xlabel("Cases closed on time", fontsize=13.5, color="#3E4C59", labelpad=8)
ax.tick_params(axis="y", labelsize=13, labelcolor=INK, length=0)
ax.tick_params(axis="x", labelsize=12, colors="#52606D", length=0)
ax.grid(axis="x", color="#E4E7EB", lw=0.8, zorder=0)
for side in ["top", "right", "left"]:
    ax.spines[side].set_visible(False)
ax.spines["bottom"].set_color("#9AA5B1")

# Title
fig.text(0.5, 1 - 0.2 / fig.get_figheight(), "311 requests most often closed late",
         fontsize=21, fontweight="bold", color=INK, ha="center", va="top")

# ---------------------------------------------------------------
# 4. Save and show
# ---------------------------------------------------------------
plt.savefig(CHARTS / "late_311_request_types.png", dpi=200, bbox_inches="tight", facecolor="white")
plt.show()
print("Saved", CHARTS / "late_311_request_types.png")