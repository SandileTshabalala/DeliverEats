"""Add scheduled plan changes and period-end cancellation state.

Revision ID: c8d5e4f2a1b0
Revises: f8c3d1e7a2b4
"""
from alembic import op
import sqlalchemy as sa


revision = "c8d5e4f2a1b0"
down_revision = "f8c3d1e7a2b4"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("restaurant_subscriptions", sa.Column("pending_plan_id", sa.String(), nullable=True))
    op.add_column("restaurant_subscriptions", sa.Column("pending_plan_effective_at", sa.DateTime(), nullable=True))
    op.add_column(
        "restaurant_subscriptions",
        sa.Column("cancel_at_period_end", sa.Boolean(), nullable=False, server_default=sa.false()),
    )


def downgrade() -> None:
    op.drop_column("restaurant_subscriptions", "cancel_at_period_end")
    op.drop_column("restaurant_subscriptions", "pending_plan_effective_at")
    op.drop_column("restaurant_subscriptions", "pending_plan_id")
