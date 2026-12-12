"""Task 1: BazarBD Module 9 architecture diagram (matplotlib -> PNG).
Also writes docs/architecture.mmd (same topology in Mermaid)."""
import pathlib

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "architecture.png"
OUT.parent.mkdir(parents=True, exist_ok=True)

fig, ax = plt.subplots(figsize=(20, 12), dpi=160)
ax.set_xlim(0, 200)
ax.set_ylim(0, 120)
ax.axis("off")
fig.patch.set_facecolor("white")


def box(x, y, w, h, title, body="", fc="#eef3fb", ec="#33527a"):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.5,rounding_size=2",
                                fc=fc, ec=ec, lw=1.7, zorder=5))
    ax.text(x + w / 2, y + h / 2 + (2.8 if body else 0), title, ha="center", va="center",
            fontsize=12, weight="bold", color="#102a4c", zorder=6)
    if body:
        ax.text(x + w / 2, y + h / 2 - 3.6, body, ha="center", va="center",
                fontsize=9.5, color="#23405e", zorder=6)


def arrow(x1, y1, x2, y2, label="", dy=2.6, color="#333333", ls="-"):
    ax.add_patch(FancyArrowPatch((x1, y1), (x2, y2), arrowstyle="-|>", mutation_scale=17,
                                 color=color, lw=1.6, linestyle=ls, shrinkA=1, shrinkB=1, zorder=4))
    if label:
        ax.text((x1 + x2) / 2, (y1 + y2) / 2 + dy, label, ha="center", fontsize=9.5,
                color=color, style="italic", zorder=7,
                bbox=dict(fc="white", ec="none", alpha=0.92, pad=1.2))


ax.text(100, 116, "BazarBD — Module 9: Auto Scaling & CI/CD (ap-southeast-2, 2 AZs)",
        ha="center", fontsize=19, weight="bold", color="#12325e")
ax.text(100, 111.5, "Users -> IGW -> ALB -> Target Group -> Backend ASG (Golden AMI) -> RDS PostgreSQL   |   GitHub -> CodePipeline -> CodeBuild -> CodeDeploy -> ASG",
        ha="center", fontsize=11.5, color="#445566")

# VPC boundary
ax.add_patch(FancyBboxPatch((26, 12), 168, 92, boxstyle="round,pad=0.8,rounding_size=3",
                            fc="none", ec="#12325e", lw=2.2, linestyle="--", zorder=1))
ax.text(29, 100.5, "VPC 10.90.0.0/16 — bazarbd-module9", fontsize=13, weight="bold", color="#12325e")

# AZ columns (labels at BOTTOM of each column to avoid the ALB spanning the top)
for x, az in [(32, "AZ-a · ap-southeast-2a"), (112, "AZ-b · ap-southeast-2b")]:
    ax.add_patch(FancyBboxPatch((x, 20), 76, 72, boxstyle="round,pad=0.6,rounding_size=2.5",
                                fc="#fbfcfe", ec="#9db4d4", lw=1.5, zorder=1))
    ax.text(x + 38, 23.2, az, ha="center", fontsize=12, weight="bold", color="#33527a", zorder=2)

# Outside actors
box(2, 84, 20, 13, "Users", "Eid-sale\ncustomers", "#fff4e0", "#b07a1e")
box(2, 44, 20, 13, "GitHub", "push to\nmain", "#eef3fb", "#33527a")

# Public tier
box(34, 88, 26, 9, "Internet GW", "", "#eef3fb", "#33527a")
box(160, 88, 28, 9, "NAT GW (per AZ)", "", "#eef3fb", "#33527a")
box(66, 86, 88, 12, "Application Load Balancer", "in PUBLIC subnets of AZ-a + AZ-b · HTTP :80", "#dcecff", "#123a6e")
box(66, 73, 88, 10, "Target Group :3000", "GET /health every 10s · ELB health checks", "#dcecff", "#123a6e")

# ASG header strip (label only, instances below it)
ax.add_patch(FancyBboxPatch((32, 63), 156, 8.5, boxstyle="round,pad=0.4,rounding_size=2",
                            fc="#e9f6ea", ec="#2e6b34", lw=1.6, zorder=2))
ax.text(110, 67.2, "Backend Auto Scaling Group — Launch Template from Golden AMI · min 2 · desired 2 · max 4 · CPU Target Tracking 50%",
        ha="center", fontsize=11.5, weight="bold", color="#1d4d24", zorder=3)

# Instances, one per AZ, in PRIVATE app subnets
box(36, 50, 68, 11, "Backend instance — AZ-a", "PRIVATE app subnet · Rust API :3000 · CodeDeploy agent", "#e6f5e6", "#2e6b34")
box(116, 50, 68, 11, "Backend instance — AZ-b", "PRIVATE app subnet · Rust API :3000 · CodeDeploy agent", "#e6f5e6", "#2e6b34")

# Database in PRIVATE DB subnets
box(62, 34, 96, 11, "RDS PostgreSQL — private DB subnets AZ-a/b", "db.t3.micro · no public access · password in SSM SecureString", "#fdecec", "#8e2f2f")

# CI/CD strip
ax.add_patch(FancyBboxPatch((32, 13.5), 156, 7.5, boxstyle="round,pad=0.4,rounding_size=2",
                            fc="#fff8e1", ec="#b07a1e", lw=1.6, zorder=3))
ax.text(110, 17.2, "CI/CD (Task 6): GitHub ─ CodeStar ─▶ CodePipeline ─▶ CodeBuild (cargo build) ─▶ CodeDeploy (ASG, OneAtATime) ─▶ new binary per instance",
        ha="center", fontsize=11, weight="bold", color="#6b4d00", zorder=4)

# Arrows
arrow(22, 90.5, 34, 92, "HTTP")
arrow(60, 92.5, 66, 92.5, "")
arrow(110, 86, 110, 83.5, "")
arrow(90, 73, 74, 61.5, "forward")
arrow(130, 73, 146, 61.5, "forward")
arrow(62, 50, 86, 45.5, "SQL :5432")
arrow(158, 50, 138, 45.5, "SQL :5432")
arrow(22, 48, 70, 21, "git push", dy=3)
arrow(174, 88, 164, 61.5, "egress via NAT (patches, SSM, S3)", color="#777777", ls="--")

ax.text(110, 9, "Subnets /24 — AZ-a: public .0, private app .10, private DB .20 · AZ-b: public .1, private app .11, private DB .21.   Frontend (Module 4 React app, app/frontend) is the static tier; graded ASG/pipeline scope = Backend API tier.",
        ha="center", fontsize=10.5, color="#445566")
ax.text(110, 4.5, "Golden AMI (Task 2) = OS + built binary + systemd unit + CodeDeploy agent.    Launch Template (Task 3) = AMI id + instance type + security group + IAM profile + first-boot user_data.",
        ha="center", fontsize=10.5, color="#445566")

plt.tight_layout()
plt.savefig(OUT, bbox_inches="tight")
print(f"wrote {OUT}")

mmd = """flowchart LR
  U[Users] -->|HTTP :80 via IGW| ALB[ALB<br/>public subnets AZ-a/b]
  ALB --> TG[Target Group :3000<br/>GET /health every 10s]
  GS[GitHub arifuzzaman-hredoy/DevOps-Module-9-Assignment] -->|CodeStar connection| CP[CodePipeline]
  CP --> CB[CodeBuild<br/>cargo build --release]
  CB --> CD[CodeDeploy<br/>ASG · OneAtATime]
  CD --> ASG
  TG --> ASG[Backend ASG<br/>Launch Template from Golden AMI<br/>min 2 · desired 2 · max 4 · CPU 50%]
  ASG -->|PostgreSQL :5432| RDS[(RDS PostgreSQL<br/>private DB subnets)]
  ASG -.->|NAT egress per AZ| NAT[NAT Gateway per AZ]
  ALB --- IGW[Internet Gateway]
"""
(ROOT / "docs" / "architecture.mmd").write_text(mmd, encoding="utf-8")
print("wrote docs/architecture.mmd")
