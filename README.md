# Last Click Attribution - Example dbt Project
## About the Data

The example data set is for **Moss & Glass**, a fictional online store selling live terrarium moss (Cushion Moss, Sheet Moss, Mood Moss and Fern Moss). It contains three raw tables in `data/attribution_db.db`:

- `pageviews` - site pageviews with UTM parameters in the URL
- `checkouts` - checkout events, including unsuccessful orders
- `marketing_data` - daily marketing spend and performance by campaign

All data is synthetic.

## Summary of Solution

This solution creates two model "fct_user_sessions" & "fct_user_attribution" that creates the foundational model for user attribution modeling - this can be used as the basis for creating the desired analysis on last click attribution. 

## How to Run

 **Set up the Environment**:

Recommended to run in python 3.11 and install requirements via pip. 

```console
pip install -r requirements.txt
```

Ensure the profiles.yml file has correct path to the db file.

```yml 
attribution_example:
target: prod
outputs:
  prod:
    type: duckdb
    path: "./data/attribution_db.db"
    threads: 1
```


2. **Run fct_user_session models**:

Use dbt command line to run project

```console
dbt run --select +fct_user_sessions
```
This will run model and any upstream tables. 

or run with tests 

```console
dbt build --select +fct_user_sessions
```

Once we have built the tables you can view the data in duckdb. 

3. Optional: Exploring data in duckdb

```console
duckdb ./data/attribution_db.db
```

## 



  

