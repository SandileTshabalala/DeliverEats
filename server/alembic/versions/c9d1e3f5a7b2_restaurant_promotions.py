"""restaurant promotions (percent / amount off, free delivery; automatic or with a code) and the deal on each order

Revision ID: c9d1e3f5a7b2
Revises: b3e5c7d9f1a2
"""
from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op

revision: str = 'c9d1e3f5a7b2'
down_revision: Union[str, Sequence[str], None] = 'b3e5c7d9f1a2'
branch_labels = None
depends_on = None


def upgrade() -> None:
    inspector = sa.inspect(op.get_bind())
    if 'promotions' not in inspector.get_table_names():
        op.create_table(
            'promotions',
            sa.Column('id', sa.String(), primary_key=True),
            sa.Column('restaurant_id', sa.String(), sa.ForeignKey('restaurants.id', ondelete='CASCADE'), nullable=False, index=True),
            sa.Column('title', sa.String(80), nullable=False),
            sa.Column('kind', sa.String(20), nullable=False),
            sa.Column('value', sa.Numeric(10, 2), nullable=False, server_default='0'),
            sa.Column('code', sa.String(20), nullable=True),
            sa.Column('min_order', sa.Numeric(10, 2), nullable=True),
            sa.Column('starts_at', sa.DateTime(), nullable=True),
            sa.Column('ends_at', sa.DateTime(), nullable=True),
            sa.Column('max_uses', sa.Integer(), nullable=True),
            sa.Column('once_per_customer', sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
            sa.Column('created_at', sa.DateTime(), nullable=True),
        )
        op.create_index('ix_promotions_restaurant_code', 'promotions', ['restaurant_id', 'code'])
    columns = {c['name'] for c in inspector.get_columns('orders')}
    if 'discount_amount' not in columns:
        op.add_column('orders', sa.Column('discount_amount', sa.Numeric(10, 2), nullable=False, server_default='0'))
    if 'promotion_id' not in columns:
        op.add_column('orders', sa.Column('promotion_id', sa.String(), sa.ForeignKey('promotions.id', ondelete='SET NULL'), nullable=True))
        op.create_index('ix_orders_promotion_id', 'orders', ['promotion_id'])
    if 'promotion_title' not in columns:
        op.add_column('orders', sa.Column('promotion_title', sa.String(80), nullable=True))
    if 'promo_code' not in columns:
        op.add_column('orders', sa.Column('promo_code', sa.String(20), nullable=True))


def downgrade() -> None:
    for column in ('promo_code', 'promotion_title'):
        op.drop_column('orders', column)
    op.drop_index('ix_orders_promotion_id', 'orders')
    op.drop_column('orders', 'promotion_id')
    op.drop_column('orders', 'discount_amount')
    op.drop_index('ix_promotions_restaurant_code', 'promotions')
    op.drop_table('promotions')
