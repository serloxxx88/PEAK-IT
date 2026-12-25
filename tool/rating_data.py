"""python tool/rating_data.py path/to/openpowerlifting-latest.zip (DuckDB 1.4+)."""
import hashlib
import json
import sys
import tempfile
import zipfile
import shutil
from pathlib import Path
import duckdb

source = Path(sys.argv[1])
with source.open('rb') as stream:
    checksum = hashlib.file_digest(stream, "sha256").hexdigest()
with tempfile.TemporaryDirectory(dir=source.parent) as tmp, zipfile.ZipFile(source) as bundle:
    csv = next(item for item in bundle.namelist() if item.endswith('.csv'))
    local = Path(tmp)/"source.csv"
    with bundle.open(csv) as src, local.open('wb') as dst:
        shutil.copyfileobj(src, dst)
    db = duckdb.connect()
    db.execute("SET threads=4")
    db.execute("""
        CREATE TEMP TABLE best AS
        WITH raw AS (SELECT Name, Sex, try_cast(BodyweightKg AS DOUBLE) AS bw,
            try_cast(Best3BenchKg AS DOUBLE) AS bench,
            try_cast(Best3SquatKg AS DOUBLE) AS squat,
            try_cast(Best3DeadliftKg AS DOUBLE) AS deadlift
        FROM read_csv(?, header=true, all_varchar=true)
        WHERE Equipment='Raw' AND Event='SBD' AND Sex IN ('M','F')
          AND try_cast(Age AS DOUBLE)>=18 AND Name IS NOT NULL
          AND try_cast(Place AS INTEGER)>0 AND try_cast(TotalKg AS DOUBLE)>0
          AND Date BETWEEN '2010-01-01' AND '2025-12-31')
        SELECT Sex, greatest(50,least(130,ceil(bw/10)*10))::INTEGER AS class,
            Name, max(bench) AS bench, max(squat) AS squat, max(deadlift) AS deadlift
        FROM raw WHERE bw>0 AND bench>0 AND squat>0 AND deadlift>0
        GROUP BY 1,2,3
    """,[str(local)])
    rules = dict(version=1, source=csv, sha256=checksum, groups={})
    for lift in ['bench','squat','deadlift']:
        for sex, weight, count, quantiles in db.execute(f"""
            SELECT Sex, class, count(*), quantile_cont({lift}, [0.5,0.75,0.9])
            FROM best GROUP BY 1,2 ORDER BY 1,2""").fetchall():
            group = rules['groups'].setdefault(f'{sex}{weight}', dict(n=count))
            if count >= 100:
                kg = [quantiles[0]*f for f in (0.55,0.7,0.85)] + quantiles
                thresholds = [int(x*2+0.5)*500 for x in kg]
                assert all(a<b for a,b in zip(thresholds,thresholds[1:]))
                group[lift] = thresholds
print({key: value['n'] for key,value in rules['groups'].items()})
Path("assets").mkdir(exist_ok=True)
Path("assets/rating_rules_v1.json").write_text(json.dumps(rules,indent=2)+'\n', encoding="utf-8")
