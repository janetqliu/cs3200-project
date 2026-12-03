import pandas as pd
from sqlalchemy import create_engine, URL, text

PASSWORD = "panda123"
FOLDER = "/Users/rickychen/Downloads/cs3200/project folder/project/normalized"

def connect(db=None):
    return create_engine(URL.create("mysql+pymysql", username="root", password=PASSWORD,
                                    host="localhost", port=3306, database=db,
                                    query={"charset": "utf8mb4"}))

# Make the database
with connect().begin() as conn:
    conn.execute(text("CREATE DATABASE IF NOT EXISTS boston_311"))
engine = connect("boston_311")

# Each table, plus which of its columns are dates
tables = {"zip_codes": [], "addresses": [], "departments": [], "teams": [],
          "service_types": [], "service_cases": ["open_date", "target_close_date", "close_date"],
          "case_locations": [], "isd_locations": [], "isd_licenses": ["issued_at", "expires_at"],
          "result_labels": [], "inspection_results": [], "inspections": ["inspected_at"]}

for name, dates in tables.items():
    df = pd.read_csv(f"{FOLDER}/{name}.csv", parse_dates=dates,
                     dtype={"zip_code": str, "ward": str, "precinct": str, "phone": str})
    df.to_sql(name, engine, index=False, if_exists="replace", chunksize=5000)
    print(name, len(df))
print("done")