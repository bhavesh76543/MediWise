Full database explanation
This is a PostgreSQL schema designed for an ERP-style inventory system. It tracks products, batches, inventory locations, and inventory transactions.

Tables and purpose

products

Stores each product/item.
Fields:
id — primary key
name — product name
sku — unique stock keeping code
description — optional details
price — sale price
currency — currency code like USD
active — whether the product is active
created_at, updated_at — timestamps

product_batches

Stores purchase or production batches for products.
Fields:
id — primary key
product_id — foreign key to products.id
sku — batch identifier
purchase_price — cost per unit
quantity — units received in batch
vendor — supplier name
received_date — when batch arrived
expiration_date — expiry date
created_at, updated_at — timestamps

inventory

Tracks current stock by product, batch, and location.
Fields:
id — primary key
product_id — foreign key to products.id
batch_id — foreign key to product_batches.id
location — warehouse or store location
quantity — current count
cost — cost per unit for inventory
created_at, updated_at — timestamps

inventory_transactions

Records inventory movements and adjustments.
Fields:
id — primary key
inventory_id — foreign key to inventory.id
transaction_type — e.g. purchase, sale, adjustment
quantity — positive or negative amount
reference — invoice/order number or note
notes — description
created_at — timestamp

Table relationships
products.id → product_batches.product_id
products.id → inventory.product_id
product_batches.id → inventory.batch_id
inventory.id → inventory_transactions.inventory_id
