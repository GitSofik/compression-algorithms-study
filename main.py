

import json
import random
import string
import time
import pandas as pd
import lz4.frame
import zstandard as zstd

# 1.Создание тестовых данных

random.seed(42)

def generate_data(data_type, rows=10000):
    records = []

    for i in range(rows):
        if data_type == "structured":
            record = {
                "id": i,
                "city": random.choice(["Москва", "Казань", "Тюмень", "Сургут"]),
                "status": random.choice(["active", "inactive"]),
                "description": "Информация о пользователе и его действиях"
            }

        elif data_type == "repetitive":
            record = {
                "id": i,
                "text": "Повторяющийся текст " * 20
            }

        else:
            record = {
                "id": i,
                "text": ''.join(
                    random.choices(string.ascii_letters + string.digits, k=150)
                )
            }

        records.append(record)

    return "\n".join(
        json.dumps(record, ensure_ascii=False)
        for record in records
    ).encode("utf-8")


# 2.Подготовка алгоритмов

zstd_compressor = zstd.ZstdCompressor(level=3)
zstd_decompressor = zstd.ZstdDecompressor()

algorithms = {
    "LZ4": (
        lz4.frame.compress,
        lz4.frame.decompress
    ),
    "ZSTD": (
        zstd_compressor.compress,
        zstd_decompressor.decompress
    )
}

# 3.Проведение измерений

results = []
REPEATS = 5

for data_type in ["structured", "repetitive", "random"]:
    original = generate_data(data_type)
    original_size = len(original)

    for name, (compress, decompress) in algorithms.items():

        #Первичный запуск
        compressed = compress(original)

        #Проверка восстановления данных
        restored = decompress(compressed)
        assert restored == original

        #Измерение сжатия
        compression_times = []

        for _ in range(REPEATS):
            start = time.perf_counter()
            compressed = compress(original)
            compression_times.append(
                time.perf_counter() - start
            )

        #Измерение распаковки
        compressed = compress(original)
        decompression_times = []

        for _ in range(REPEATS):
            start = time.perf_counter()
            restored = decompress(compressed)
            decompression_times.append(
                time.perf_counter() - start
            )

        compressed_size = len(compressed)

        results.append({
            "Тип данных": data_type,
            "Алгоритм": name,
            "Исходный размер, КБ": round(original_size / 1024, 2),
            "Сжатый размер, КБ": round(compressed_size / 1024, 2),
            "Коэффициент сжатия": round(
                original_size / compressed_size, 3
            ),
            "Сжатие, %": round(
                (1 - compressed_size / original_size) * 100, 2
            ),
            "Время сжатия, мс": round(
                sum(compression_times) / REPEATS * 1000, 3
            ),
            "Время распаковки, мс": round(
                sum(decompression_times) / REPEATS * 1000, 3
            )
        })

# 4.Вывод результатов

df = pd.DataFrame(results)

print("РЕЗУЛЬТАТЫ ЭКСПЕРИМЕНТА")
print(df.to_string(index=False))

print("\nПроверка восстановления:")
print("Все тесты пройдены успешно.")

