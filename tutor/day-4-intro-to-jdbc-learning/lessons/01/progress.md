# Lesson 1: Day 4: Intro to JDBC
Topic: Day 4: Intro to JDBC · Started 2026-11-28 · Updated 2026-11-30 22:42
(Reconstructed from state.json at the start of lesson 2.)

## Skills
- **What JDBC is, steps & drivers** (`jdbc-basics`): 3/5 · last checked 2026-11-30 · traced typo to server as SQLException; swap = driver + server
- **Connections, URLs & transactions** (`connections`): 3/5 · last checked 2026-11-29 · TWR solid after much work; skipped TWR trap in code review — due for review
- **Statement / Prepared / Callable** (`statements`): 4/5 · last checked 2026-11-30 · unaided: injection, setInt(0), executeQuery on DELETE
- **ResultSet & the cursor** (`resultset`): 4/5 · last checked 2026-11-30 · unaided: get before next() bug; 1-based columns
- **Navigating ResultSet rows** (`resultset-navigation`): 3/5 · last checked 2026-11-30 · isBeforeFirst, relative(-2), absolute(11) right
- **ConnectionFactory** (`connection-factory`): 4/5 · last checked 2026-11-30 · rejected "share one connection" trap
- **DAO pattern** (`dao`): 4/5 · last checked 2026-11-30 · found all 5 bugs in a DAO review, 0 traps

## Misconceptions
- Open: called a prepared statement a "stored routine"
- Resolved: 0-based columns; cursor starts on row 1; TWR closes anything in try; singleton = one shared connection; default ResultSet scrolls

## Next time
- Review `connections` (try-with-resources in code review)
- Re-check the "stored routine" confusion (PreparedStatement vs CallableStatement)
