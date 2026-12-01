# Lesson 2: Simple and Prepared Statements, SQL injection
Topic: JDBC: statements & SQL injection · Started 2026-12-01 · Updated 2026-12-01 01:29

## Skills
- **PreparedStatement params & reuse** (`prepared-params`): 1/5 · last checked 2026-12-01 · setter call order vs placeholder index right; said `?` works for a table name and a re-executed PS resets unchanged params to NULL
- **Properties files & env vars** (`properties-config`): 1/5 · last checked 2026-12-01 · knew key=value + per-environment files, saw getProperty("URL") = "dbUrl"; missed that the file holds env var names, didn't know System.getenv
- Note: learner hasn't read the lesson-2 material; teach new parts briefly before asking
- **How SQL injection works** (`sql-injection`): 2/5 · last checked 2026-12-01 · wrote the injected login SQL, chose "first member returned"; AND-before-OR not stated explicitly
- **Defending against injection** (`injection-defense`): 1/5 · last checked 2026-12-01 · "never append user input"; no whitelist, couldn't say why `?` can't hold a column name
- Carried over: `connections` 3/5 (due for review), `statements` 4/5, others see lessons/01/progress.md

## Misconceptions
- Open: `?` placeholder can stand for a table name
- Open: parameters reset to NULL after each execute
- Open (from lesson 1): called a prepared statement a "stored routine"

## Covered
- Diagnostic: login-bypass injection trace; PS placeholder cases; told: never-set parameter → SQLException at execute

## Next time / next up
- Teach: placeholders are values only (query plan) → whitelist for ORDER BY/table names
- Teach: parameters retain values until reset / clearParameters()
- Review `connections`
