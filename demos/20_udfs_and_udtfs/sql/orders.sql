-- The ghost kitchen's orders, the same rows as kitchen.py.
CREATE OR REPLACE TEMPORARY VIEW orders AS SELECT * FROM VALUES
  (1001, 'ana',   DATE'2026-11-02', '2x Khao Soi; 1x Birria Tacos', 'spice=hot;allergy=peanut', 46.50D),
  (1002, 'ana',   DATE'2026-11-09', '1x Pad See Ew',                'spice=mild',               15.00D),
  (1003, 'bo',    DATE'2026-11-03', '3x Birria Tacos; 2x Horchata', 'allergy=dairy',            54.00D),
  (1004, 'ana',   DATE'2026-11-20', '4x Khao Soi',                  'spice=hot',                66.00D),
  (1005, 'bo',    DATE'2026-12-28', '2x Pad See Ew; 1x Horchata',   NULL,                       35.50D),
  (1006, 'chidi', DATE'2026-11-05', '1x  Birria   Tacos ',          'spice=medium',             14.00D),
  (1007, 'ana',   DATE'2026-11-27', '5x Horchata',                  NULL,                       25.00D)
  AS t(order_id, customer, ordered_on, items, notes, total);
