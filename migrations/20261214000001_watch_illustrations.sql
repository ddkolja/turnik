-- Картинки техники для часов: [исходное положение, вторая фаза]. Отдельно от фото для телефона (image_urls).
ALTER TABLE exercises ADD COLUMN watch_image_urls text[] NOT NULL DEFAULT '{}';
