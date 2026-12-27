-- Expand Galatama bait ingredients with authentic Indonesian species-specialist ingredients
-- and realistic cross-species preference/deterrence profiles.
INSERT INTO bait_ingredients (id, name, ingredient_type, gold_price, aroma_profile, species_affinity) VALUES
    ('ing_cacing_kalung', 'Cacing / Hati', 'meat_protein', 70, '{"amis":0.95,"daging":0.92}'::jsonb, '{"lele_master":1.50,"bawal":1.26,"patin":1.05,"ikan_mas":0.56,"ikan_mas_babon":0.58}'::jsonb),
    ('ing_tuna_deho', 'Tuna Deho', 'fish_protein', 85, '{"gurih":0.92,"amis":0.72}'::jsonb, '{"ikan_mas_babon":1.46,"ikan_mas":1.38,"lele_master":1.24,"bawal":1.18,"patin":1.12}'::jsonb),
    ('ing_kacang_mede', 'Kacang Mede', 'nut_aroma', 65, '{"gurih":0.90,"kacang":0.95}'::jsonb, '{"bawal":1.48,"patin":1.22,"ikan_mas":1.10,"lele_master":0.66}'::jsonb),
    ('ing_roti_santan', 'Roti Santan', 'creamy_base', 55, '{"santan":0.90,"manis":0.78}'::jsonb, '{"patin":1.50,"ikan_mas":1.22,"ikan_mas_babon":1.20,"bawal":1.14,"lele_master":0.64}'::jsonb)
ON CONFLICT (id) DO UPDATE SET
    name = EXCLUDED.name,
    ingredient_type = EXCLUDED.ingredient_type,
    gold_price = EXCLUDED.gold_price,
    aroma_profile = EXCLUDED.aroma_profile,
    species_affinity = EXCLUDED.species_affinity;

UPDATE bait_ingredients SET species_affinity = '{"lele_master":1.42,"bawal":1.20,"patin":1.12,"ikan_mas":0.72,"ikan_mas_babon":0.76}'::jsonb WHERE id = 'ing_essen_lele';
UPDATE bait_ingredients SET species_affinity = '{"ikan_mas_babon":1.28,"ikan_mas":1.24,"bawal":1.22,"patin":1.18,"lele_master":0.68}'::jsonb WHERE id = 'ing_jagung_manis';
UPDATE bait_ingredients SET species_affinity = '{"ikan_mas_babon":1.26,"ikan_mas":1.22,"patin":1.28,"bawal":1.16,"lele_master":0.62}'::jsonb WHERE id = 'ing_vanili_wangi';
UPDATE bait_ingredients SET species_affinity = '{"ikan_mas_babon":1.36,"ikan_mas":1.28,"patin":1.32,"lele_master":0.68}'::jsonb WHERE id = 'ing_essen_pandan';
