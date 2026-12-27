-- Expand multi-tier Galatama equipment progression including Neklin Anti-Bawal Leader & Monster Rods/Reels/Lines.
INSERT INTO equipment (id, category, name, rarity, min_level, gold_price, diamond_price, max_tension_kg, cast_distance_m, drag_smoothness, durability_max, stats_json) VALUES
    ('rod_fiber_harian', 'rod', 'Joran Fiber Harian 195cm', 'uncommon', 1, 220, 0, 9.0, 22.0, 0.78, 125, '{}'::jsonb),
    ('rod_graphite_bogor', 'rod', 'Joran Graphite Telaga Bogor 225cm', 'epic', 3, 880, 0, 14.5, 26.5, 0.89, 190, '{}'::jsonb),
    ('rod_toray_monster', 'rod', 'Joran Karbon Toray Monster 255cm', 'legendary', 6, 2600, 75, 21.5, 29.0, 0.96, 320, '{}'::jsonb),
    ('rod_raja_galatama', 'rod', 'Joran Raja Empang Nusantara 270cm', 'legendary', 8, 4200, 120, 25.0, 30.0, 0.98, 400, '{}'::jsonb),
    ('reel_empang_2000', 'reel', 'Reel Empang Smooth 2000', 'uncommon', 1, 200, 0, 9.2, 22.0, 0.82, 125, '{}'::jsonb),
    ('reel_dragmaster_4000', 'reel', 'Reel DragMaster Carbon 4000', 'epic', 3, 820, 0, 15.0, 25.5, 0.92, 195, '{}'::jsonb),
    ('reel_monster_6000', 'reel', 'Reel Monster Drag 6000 Pro', 'legendary', 7, 3200, 95, 24.0, 29.0, 0.98, 360, '{}'::jsonb),
    ('line_mono_12lb', 'line', 'Senar Monofilament Lentur 12lb', 'uncommon', 1, 160, 0, 8.8, 21.5, 0.82, 120, '{}'::jsonb),
    ('line_neklin_bawal', 'line', 'Seling Neklin Anti-Gigi Bawal 14.5kg', 'epic', 2, 540, 0, 14.5, 23.0, 0.89, 175, '{"anti_bawal_teeth":"true"}'::jsonb),
    ('line_pe5_monster', 'line', 'Senar Braided PE 5.0 Monster 50lb', 'legendary', 6, 2200, 60, 24.0, 28.0, 0.96, 300, '{}'::jsonb),
    ('hook_carbon_s4', 'hook', 'Kail Baja Barbless Harian #4', 'uncommon', 1, 130, 0, 10.5, 21.0, 0.86, 130, '{"hook_type":"single_barbless","hook_size":"4","barbless":"true","max_hooks":"1"}'::jsonb),
    ('hook_monster_s1', 'hook', 'Kail Forged Barbless Monster #1', 'epic', 4, 680, 0, 24.0, 23.0, 0.95, 240, '{"hook_type":"single_barbless","hook_size":"1","barbless":"true","max_hooks":"1"}'::jsonb)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    rarity = EXCLUDED.rarity,
    min_level = EXCLUDED.min_level,
    gold_price = EXCLUDED.gold_price,
    diamond_price = EXCLUDED.diamond_price,
    max_tension_kg = EXCLUDED.max_tension_kg,
    cast_distance_m = EXCLUDED.cast_distance_m,
    drag_smoothness = EXCLUDED.drag_smoothness,
    durability_max = EXCLUDED.durability_max,
    stats_json = EXCLUDED.stats_json;
