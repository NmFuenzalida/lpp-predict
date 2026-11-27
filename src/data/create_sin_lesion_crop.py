import os
import random
from PIL import Image
from pathlib import Path

# Configuracion
INPUT_BASE_DIR = Path("data/raw")
OUTPUT_DIR = INPUT_BASE_DIR / "sin_lesion"
CROP_SIZE = 224  # Tamaño estandar para EfficientNet
TARGET_IMAGES_PER_STAGE = 100  # Cuantas vamos a extraer por cada estadio principal
CATEGORIES_TO_SAMPLE = ["estadio_1", "estadio_2", "estadio_3", "estadio_4"]

def ensure_dir(directory):
    if not os.path.exists(directory):
        os.makedirs(directory)

def get_corner_crop(img, crop_size=224):
    """
    Toma un parche de 224x224 de una de las 4 esquinas aleatoriamente.
    Las lesiones suelen estar centradas, por lo que las esquinas suelen ser piel sana o sábanas.
    """
    w, h = img.size
    
    # Si la imagen es muy pequeña, es riesgoso recortar porque podríamos agarrar la lesión
    if w <= crop_size * 1.5 or h <= crop_size * 1.5:
        return None

    corner = random.choice(['top_left', 'top_right', 'bottom_left', 'bottom_right'])
    
    if corner == 'top_left':
        box = (0, 0, crop_size, crop_size)
    elif corner == 'top_right':
        box = (w - crop_size, 0, w, crop_size)
    elif corner == 'bottom_left':
        box = (0, h - crop_size, crop_size, h)
    else: # bottom_right
        box = (w - crop_size, h - crop_size, w, h)
        
    return img.crop(box)

def main():
    print("Iniciando script de Cropping Inverso para generar clase 'sin_lesion'...")
    ensure_dir(OUTPUT_DIR)
    
    total_generated = 0
    
    for category in CATEGORIES_TO_SAMPLE:
        category_dir = INPUT_BASE_DIR / category
        if not category_dir.exists():
            print(f"Carpeta no encontrada, ignorando: {category_dir}")
            continue
            
        images = list(category_dir.glob("*.jpg")) + list(category_dir.glob("*.png")) + list(category_dir.glob("*.jpeg"))
        
        if not images:
            continue
            
        print(f"\nProcesando {category} ({len(images)} imágenes disponibles)...")
        
        # Mezclamos para que sea aleatorio
        random.shuffle(images)
        
        generated_for_this_stage = 0
        
        for img_path in images:
            if generated_for_this_stage >= TARGET_IMAGES_PER_STAGE:
                break
                
            try:
                with Image.open(img_path) as img:
                    # Nos aseguramos de trabajar en RGB
                    img = img.convert("RGB")
                    
                    crop = get_corner_crop(img, CROP_SIZE)
                    
                    if crop is not None:
                        # Guardamos con un nombre que indica de dónde vino
                        out_filename = f"bgcrop_{category}_{generated_for_this_stage}_{img_path.name}"
                        out_path = OUTPUT_DIR / out_filename
                        crop.save(out_path)
                        
                        generated_for_this_stage += 1
                        total_generated += 1
            except Exception as e:
                print(f"  Error procesando {img_path.name}: {e}")
                
        print(f"  -> Generadas {generated_for_this_stage} imágenes de fondos/piel sana.")
        
    print(f"\n¡PROCESO TERMINADO! Se generaron {total_generated} imágenes en la carpeta '{OUTPUT_DIR}'")
    print("IMPORTANTE: Por favor, abre la carpeta y revisa visualmente las imágenes generadas.")
    print("Si ves alguna foto donde accidentalmente se haya recortado un pedazo de herida, ¡BÓRRALA!")

if __name__ == "__main__":
    main()
