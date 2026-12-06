"""Add restaurant applications for platform admin review.

Revision ID: d3e5f7a9b1c2
Revises: c8d5e4f2a1b0, c9d1e3f5a7b2
"""
from alembic import op
import sqlalchemy as sa


revision = "d3e5f7a9b1c2"
down_revision = ("c8d5e4f2a1b0", "c9d1e3f5a7b2")
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "restaurant_applications",
        sa.Column("id", sa.String(), nullable=False),
        sa.Column("restaurant_name", sa.String(length=120), nullable=False),
        sa.Column("owner_name", sa.String(length=120), nullable=False),
        sa.Column("owner_email", sa.String(length=254), nullable=False),
        sa.Column("owner_phone", sa.String(length=30), nullable=False),
        sa.Column("address", sa.String(length=300), nullable=False),
        sa.Column("cuisine_type", sa.String(length=80), nullable=False),
        sa.Column("menu_size", sa.String(length=20), nullable=False),
        sa.Column("has_delivery_drivers", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="new"),
        sa.Column("internal_notes", sa.Text(), nullable=True),
        sa.Column("submitted_at", sa.DateTime(), nullable=False),
        sa.Column("updated_at", sa.DateTime(), nullable=False),
        sa.Column("reviewed_at", sa.DateTime(), nullable=True),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_restaurant_applications")),
    )
    op.create_index(op.f("ix_restaurant_applications_owner_email"), "restaurant_applications", ["owner_email"], unique=False)
    op.create_index(op.f("ix_restaurant_applications_status"), "restaurant_applications", ["status"], unique=False)
    op.create_index("ix_restaurant_applications_submitted_at", "restaurant_applications", ["submitted_at"], unique=False)


def downgrade() -> None:
    op.drop_index("ix_restaurant_applications_submitted_at", table_name="restaurant_applications")
    op.drop_index(op.f("ix_restaurant_applications_status"), table_name="restaurant_applications")
    op.drop_index(op.f("ix_restaurant_applications_owner_email"), table_name="restaurant_applications")
    op.drop_table("restaurant_applications")
