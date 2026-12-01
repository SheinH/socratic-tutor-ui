# JDBC Refresher: learner notes (condensed)

## Quiz items supplied
1. "DriverManager is the first interface you need to use in order to set up JDBC functionality." TRUE / FALSE.
   Learner picked TRUE. Key point: DriverManager is a class (java.sql.DriverManager), not an interface, so the statement is FALSE as worded.
2. SQL constraints: to allow only age > 18 in column Age of table Person, which constraint? NOT NULL / CHECK / DEFAULT / UNIQUE.
   Learner picked NOT NULL. Correct: CHECK (Age > 18).

## Learner request
Put JDBC aside for now; tutor on SQL constraints first.

## Constraint facts (beyond the notes, standard SQL)
- NOT NULL: column must have a value; says nothing about which value.
- UNIQUE: no two rows share the value (NULLs usually allowed, often several).
- CHECK (condition): every row must satisfy the boolean condition, e.g. CHECK (Age > 18).
- DEFAULT value: used when an INSERT omits the column; doesn't restrict values.
- PRIMARY KEY: NOT NULL + UNIQUE, one per table.
- FOREIGN KEY: value must exist in the referenced table's key.
