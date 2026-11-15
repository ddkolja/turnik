BEGIN;
UPDATE exercises SET "descriptionRu"='Стаккато (коротко, отрывисто). ' || "descriptionRu"
  WHERE id IN ('voc-stakkato','voc-consonants') AND "descriptionRu" NOT LIKE 'Стаккато%' AND "descriptionRu" NOT LIKE 'Легато%';
UPDATE exercises SET "descriptionRu"='Легато (плавно, связно). ' || "descriptionRu"
  WHERE id LIKE 'voc-%' AND id NOT IN ('voc-stakkato','voc-consonants','voc-jaw','voc-artikulyatsiya')
    AND "descriptionRu" NOT LIKE 'Стаккато%' AND "descriptionRu" NOT LIKE 'Легато%';
COMMIT;
