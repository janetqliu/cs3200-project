"""
Charts for the licensing and alcohol analysis (Q5-Q7).

Values are taken from the MySQL query results for Q5 (alcohol vs. fail rate),
Q6 (closing time vs. sanitation violations), and Q7 (capacity vs. violations).
Requires matplotlib.
"""
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

# Output files
OUT_Q5_Q6 = "q5_q6_licensing (1).png"
OUT_Q7_WIDE = "q7_capacity.png"
OUT_Q7_COMPACT = "chart_capacity_compact.png"

NAVY, ORANGE, GREY = "#1f3a5f", "#e07a1f", "#9aa5b1"

# ---- Query results -------------------------------------------------------
# Q5: alcohol vs. no alcohol
q5_labels = ["Serves alcohol", "No alcohol"]
q5_fail_pct = [46.4, 47.0]
q5_addresses = [714, 1039]

# Q6: late-night vs. earlier closing (sanitation violations per inspection)
q6_labels = ["Late-night\n(after 1 AM / 24h)", "Earlier closing"]
q6_san_per_insp = [1.15, 1.21]
q6_addresses = [414, 1330]

# Q7: capacity groups
q7_groups = ["Under 50", "50-149", "150-299", "300+"]
q7_fail_pct = [48.9, 48.4, 46.1, 37.4]
q7_viol_per_insp = [4.91, 4.89, 4.39, 3.09]
q7_addresses = [880, 345, 163, 120]
q7_colors = [NAVY, NAVY, NAVY, ORANGE]


def clean(ax):
    ax.spines[["top", "right"]].set_visible(False)


# ---- Chart 1: Q5 + Q6 ------------------------------------------------------
fig, ax = plt.subplots(1, 2, figsize=(11, 4.8))

bars = ax[0].bar(q5_labels, q5_fail_pct, color=[NAVY, GREY], width=0.55)
ax[0].set_ylim(0, 60)
ax[0].set_ylabel("Failed inspections (% of pass/fail)")
ax[0].set_title("Q5: Alcohol license vs. fail rate", fontsize=13, fontweight="bold")
for r, v, n in zip(bars, q5_fail_pct, q5_addresses):
    ax[0].text(r.get_x() + r.get_width() / 2, v + 1, f"{v}%", ha="center", fontsize=11)
    ax[0].text(r.get_x() + r.get_width() / 2, 2, f"{n:,} addresses",
               ha="center", color="white", fontsize=9)

bars = ax[1].bar(q6_labels, q6_san_per_insp, color=[ORANGE, GREY], width=0.55)
ax[1].set_ylim(0, 1.6)
ax[1].set_ylabel("Sanitation violations per inspection")
ax[1].set_title("Q6: Closing time vs. sanitation violations", fontsize=13, fontweight="bold")
for r, v, n in zip(bars, q6_san_per_insp, q6_addresses):
    ax[1].text(r.get_x() + r.get_width() / 2, v + 0.03, f"{v:.2f}", ha="center", fontsize=11)
    ax[1].text(r.get_x() + r.get_width() / 2, 0.05, f"{n:,} addresses",
               ha="center", color="white", fontsize=9)

for a in ax:
    clean(a)
fig.text(0.5, 0.01,
         "Pass/fail inspections only. Only Licensing Board licenses that match an inspected address are included.",
         ha="center", fontsize=8.5, color="#555")
plt.tight_layout(rect=[0, 0.04, 1, 1])
plt.savefig(OUT_Q5_Q6, dpi=200)
plt.close()

# ---- Chart 2: Q7 side-by-side ----------------------------------------------
fig, ax = plt.subplots(1, 2, figsize=(11, 4.6))

b = ax[0].bar(q7_groups, q7_fail_pct, color=NAVY)
ax[0].set_title("Fail rate by licensed capacity", fontsize=13, fontweight="bold")
ax[0].set_ylabel("Failed inspections (% of pass/fail)")
ax[0].set_xlabel("Largest licensed capacity at the address")
ax[0].set_ylim(0, 60)
for r, v, n in zip(b, q7_fail_pct, q7_addresses):
    ax[0].text(r.get_x() + r.get_width() / 2, v + 1, f"{v}%", ha="center", fontsize=10)
    ax[0].text(r.get_x() + r.get_width() / 2, 2, f"n={n}", ha="center", color="white", fontsize=9)

b2 = ax[1].bar(q7_groups, q7_viol_per_insp, color=ORANGE)
ax[1].set_title("Violations per inspection by capacity", fontsize=13, fontweight="bold")
ax[1].set_ylabel("Average violations per inspection")
ax[1].set_xlabel("Largest licensed capacity at the address")
ax[1].set_ylim(0, 6)
for r, v in zip(b2, q7_viol_per_insp):
    ax[1].text(r.get_x() + r.get_width() / 2, v + 0.1, f"{v}", ha="center", fontsize=10)

for a in ax:
    clean(a)
fig.text(0.5, 0.01,
         "n = addresses per group (1,508 total; licenses with no capacity excluded). Pass/fail inspections only.",
         ha="center", fontsize=8.5, color="#555")
plt.tight_layout(rect=[0, 0.04, 1, 1])
plt.savefig(OUT_Q7_WIDE, dpi=200)
plt.close()

# ---- Chart 3: Q7 compact (single panel) -------------------------------------
fig, ax = plt.subplots(figsize=(5.2, 3.5))
bars = ax.bar(range(4), q7_viol_per_insp, color=q7_colors, width=0.62)
ax.set_xticks(range(4))
ax.set_xticklabels([f"{g}\n{f}% fail" for g, f in zip(q7_groups, q7_fail_pct)], fontsize=10.5)
ax.set_ylim(0, 6)
ax.set_ylabel("Violations per inspection", fontsize=11)
ax.set_xlabel("Licensed capacity (seats)", fontsize=11)
ax.set_title("Violations per inspection by capacity", fontsize=13, fontweight="bold", loc="left")
for r, v, n in zip(bars, q7_viol_per_insp, q7_addresses):
    ax.text(r.get_x() + r.get_width() / 2, v + 0.1, f"{v:.2f}", ha="center",
            fontsize=12, fontweight="bold")
    ax.text(r.get_x() + r.get_width() / 2, 0.15, f"n={n}", ha="center",
            fontsize=9.5, color="white")
clean(ax)
ax.tick_params(axis="y", labelsize=10.5)
fig.text(0.02, 0.005, "n = addresses (1,508 total). Pass/fail inspections only.",
         fontsize=8, color="#555")
plt.tight_layout(rect=[0, 0.03, 1, 1])
plt.savefig(OUT_Q7_COMPACT, dpi=250)
plt.close()

print("Charts saved.")
