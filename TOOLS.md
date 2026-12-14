# Инструменты PixelForge 0.4

Справочник для iPhone. Сходство с Photoshop оценивается по действиям, доступным пользователю. Точное совпадение алгоритмов, цвета и границ выделения не проверено. В таблице каждая кнопка панели относится к одной группе.

| Группа | Инструменты | Действия и ограничения |
|---|---|---|
| Навигация и измерение (4) | Сдвиг, обзор, лупа, линейка | Перемещение слоя, его масштаб и угол. Обзор и увеличение до 10× относительно вписывания, измерение в пикселях и градусах. Сдвиг перемещает слой целиком. |
| Коррекция (1) | Эффекты | 22 регулируемых эффекта и LUT. Каждый эффект может использовать отдельную маску области. LUT применяется ко всему слою. |
| Выделение (8) | Область, овал, строка, столбец, лассо, контур, палочка, объект | Новое выделение, добавление, вычитание, пересечение. Строка и столбец имеют толщину один пиксель. На iOS 17+ касание выбирает один объект. Рамка выбирает объект с наибольшим отношением площади пересечения к объединению. Для всего переднего плана есть «Все объекты». На iOS 16 доступна ручная рамка. |
| Рисование и цвет (6) | Кисть, карандаш, пипетка, эталон цвета, замена цвета, кисть истории | У карандаша отключено сглаживание. Замена цвета работает в режиме наложения «Цвет» по мазку. Снимок для истории создаётся вручную и хранится в памяти. |
| Стирание (2) | Ластик, удаление по цвету | По мазку или по образцу с допуском и поиском смежных пикселей. |
| Маска (1) | Маска | Скрывает или восстанавливает участки без стирания исходных пикселей. |
| Заливка (2) | Заливка, градиент | Заливка по образцу или линейный и радиальный градиент между двумя цветами. |
| Ретушь (7) | Штамп, размытие, резкость, осветлить, затемнить, губка, палец | Штамп переносит образец. Кисти меняют локальную резкость, экспозицию и насыщенность. «Палец» переносит пиксели из начала мазка. |
| Типографика (1) | Текст | Шрифты TTF и OTF, размер и цвет, растеризация при размещении. |
| Рисование фигур (6) | Прямоугольник, эллипс, треугольник, многоугольник, звезда, линия | Контур или заливка. Фигуры рисуются прямо на активном слое. Для независимого перемещения добавьте пустой слой перед рисованием. |
| Кадрирование (1) | Кадр | Обрезка всех слоёв по рамке и поворот на 90°. Сбрасывает выделение. |

Сравнение с настольным Photoshop показывает и ограничения. Отсутствуют перо и редактируемые векторные контуры, магнитное лассо, микшерная кисть, интеллектуальное восстановление с учётом содержимого, смарт-объекты, корректирующие слои, форматы PSD и ABR. Палочка использует разницу каналов RGBA и четырёхсвязную область. У локальных кистей нет настройки жёсткости и защиты тонов.

## Документация Adobe

- [Soften hard edges or reduce detail with the Blur tool](https://helpx.adobe.com/photoshop/desktop/effects-filters/blur-sharpen-filters/blur-specific-areas-with-the-blur-tool.html)
- [Dodge or burn image areas](https://helpx.adobe.com/photoshop/desktop/repair-retouch/adjust-light-tone/dodge-or-burn-image-areas.html)
- [Drawing tools overview](https://helpx.adobe.com/photoshop/desktop/draw-shapes-paths/create-shapes/drawing-tools-overview.html)
- [Enhance edge contrast with the Sharpen tool](https://helpx.adobe.com/photoshop/desktop/effects-filters/blur-sharpen-filters/enhance-edge-contrast-with-the-sharpen-tool.html)
- [Fill adjacent areas with similar colors](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/fill-objects-selections-layers/fill-paint-bucket-tool.html)
- [Make selections with the Marquee tools](https://helpx.adobe.com/photoshop/desktop/make-selections/get-started-selections/make-selections-with-marquee-tools.html)
- [Overview of navigation and measuring tools](https://helpx.adobe.com/photoshop/desktop/use-grids-measurement-guides/alignment-grids-guides/navigation-and-measuring-tools-overview.html)
- [Painting tools overview](https://helpx.adobe.com/photoshop/desktop/apply-painting-techniques/fill-objects-selections-layers/painting-tools-overview.html)
- [Retouch tools overview](https://helpx.adobe.com/photoshop/desktop/repair-retouch/remove-objects-fill-space/retouch-tools-overview.html)
- [Select areas by color with the Magic Wand tool](https://helpx.adobe.com/photoshop/desktop/make-selections/automatic-color-based-selections/select-areas-by-color-with-the-magic-wand-tool.html)
- [Selection tools overview](https://helpx.adobe.com/photoshop/desktop/make-selections/get-started-selections/selection-tools-overview.html)

## Локальные фильтры

После выделения нажмите «Размыть» или «Эффекты» на панели над инструментами. Каждый подтверждённый фильтр получает собственную маску, силу и растушёвку. В меню ƒx можно менять параметры, включать и выключать фильтры, переставлять их в списке, загружать выделение и удалять записи. Пиксели исходного слоя сохраняются. В Photoshop смарт-фильтры одного смарт-объекта используют общую маску. PixelForge хранит отдельную маску для каждой записи.

- [Выделение объекта](https://helpx.adobe.com/photoshop/desktop/make-selections/get-started-selections/select-objects-with-object-selection-tool.html)
- [Растушёвка](https://helpx.adobe.com/photoshop/desktop/make-selections/refine-modify-selections/define-feathered-edges.html)
- [Смарт-фильтры](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/apply-and-manage-smart-filters.html)
- [Маски фильтров](https://helpx.adobe.com/photoshop/desktop/effects-filters/smart-filters/mask-smart-filter-effects.html)

## Общие настройки фильтров слоя

Выделите фрагмент, откройте «Эффекты» и измените ползунок. Фильтр запоминает эту область вместе со слоем. При снятии выделения эффект остаётся внутри сохранённой области. Для его расширения используйте «…» → «На весь слой». Удерживайте глаз для сравнения без выбранного эффекта. При сравнении остальные слои и эффекты остаются видимыми.

- Размытие по Гауссу использует CIGaussianBlur. Радиус задаётся в пикселях исходного слоя с точностью 0,1 в пределах 0–250. При нуле фильтр пропускается. Крайние пиксели продолжаются за границу изображения, чтобы не образовывалась прозрачная рамка. Маска ограничивает результат, фильтр может брать соседние пиксели за её пределами.
- В размытии в движении нажмите «Сила ⇄», чтобы перейти к углу. При радиальном размытии касание холста задаёт центр приближения. Режима вращения нет.
- Контурная резкость имеет силу и радиус. В отличие от Photoshop отдельного порога нет. «Размытие по рамке» усредняет соседние пиксели. Для подавления шума используется CINoiseReduction.
- В пресет входят значения эффектов, угол размытия в движении и радиус контурной резкости. Маски и координаты центра относятся к конкретному проекту и не переносятся.

[Справочник эффектов Adobe](https://helpx.adobe.com/photoshop/desktop/effects-filters/blur-sharpen-filters/filter-effects-reference.html)
