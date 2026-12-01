# Day 2 notes (condensed source material for tutoring)

Condensed from the learner's Day 2 course notes. Base subskills, questions and
answers on this; don't teach beyond it without saying so.

## 1. Introduction to SDLC
- **SDLC = Software Development Life Cycle**: applying standard business practices to building software.
- Usually **6-8 steps**: Planning, Requirements, Design, Build, Document, Test, Deploy, Maintain.
  Project managers may **combine, split or omit** steps depending on scope (not all steps are mandatory).
- Purpose: measure and improve the development process; fine-grained analysis of each step to find
  inefficiencies and higher costs; reduce costs, deliver faster, meet/exceed customer needs.
- Used by software engineers, developers (plans, designs) and cross-functional teams (collaborate across stages).
  Organizations choose among SDLC process models.
- **Value / importance**: framework and method; plan before development and analyze requirements;
  estimate costs early and predict costly mistakes; systematic process with testing before rollout → quality;
  basis for evaluating the software's effectiveness. (It is NOT a rigid framework.)
- **Stages**:
  - *Planning*: project leaders evaluate the terms: labor/material costs, timetable and target goals,
    teams and leadership structure. Stakeholder feedback (customers, developers, SMEs, sales reps).
    Defines scope and purpose; sets boundaries so the project doesn't expand/shift.
  - *Define requirements* (part of planning): what the app must do (e.g. social app: connect with a friend;
    inventory: search) and resources needed (e.g. the custom manufacturing machine).
  - *Design & prototyping*: architecture, UI, platforms, programming (methods of solving problems),
    communications (with servers / other instances), security (SSL, passwords, credential storage).
    Prototype = early version showing how it looks and works; shown to stakeholders for feedback.
    Cheaper to change a prototype than rewrite code in development. Prototyping costs some time/resources.
  - *Software development*: writing the code; one dev or many teams. Use source code management /
    access control to track changes and keep team work compatible. SDLC anticipates delays (waiting on
    tests, compiling) so devs can be given other work.
    *Documentation*: formal (user guide) or informal (code comments); first-launch tours, videos,
    troubleshooting guides, FAQs.
  - *Testing*: before users get it. Much is automated (e.g. security). Simulated production environment
    for complex deployments. Each function works; parts work together; performance testing (hangs/lags).
    Fewer bugs → higher satisfaction and usage.
  - *Deployment*: make it available; often automated (download link, app store). Can be complex
    (company-wide database upgrade integrating with other systems).
  - *Operations & maintenance*: in use in the field; users find bugs testing missed; fixes can spawn new
    development cycles; iterative models plan new features per release, each a new cycle.

## 2. Agile
- Designed by developers to **put customer needs first**; strong focus on user experience and input;
  responsive to customer feedback; releases quickly to respond to a changing market. Needs a strong team
  with excellent communication. Risk: going off-track by relying too heavily on customer feedback.
- Advantages: responsive (user/customer input); reduced scope vs Waterfall → better time allocation and
  estimation. (Summary also lists: realistic approach, minimum resources, flexibility, little planning.)
- Disadvantages: final product depends on the customer (unclear customer → wrong direction);
  if done badly, inadequate documentation → hinders handing over to new members.
- **Roles (Scrum)**:
  - *Product Owner*: maximizes product value; manages the product backlog; defines and prioritizes user
    stories; voice of the customer.
  - *Scrum Master*: facilitates Scrum; removes impediments; ensures Scrum practices; coaches on Agile.
    **Servant-leader, no direct authority** over team members (coach/guide, not supervisor).
  - *Development team*: cross-functional (designers, developers, testers…), self-organizing, collaborative,
    completes sprint goals.
- Real world: Philips (Agile coaches, Scrum boards, smaller teams → faster reaction, less bureaucracy,
  ownership). VistaPrint (Waterfall: 60+ days ideation→delivery for 40 h of real work; Agile cut lead
  time from 40 to 15 days).
- **4 core values** (Agile Manifesto; also 12 principles):
  1. Individuals and interactions over processes and tools
  2. Working software over comprehensive documentation
  3. Customer collaboration over contract negotiation
  4. Responding to change over following a plan (biggest departure; change used to be an expense to avoid;
     each sprint is a chance to review and course-correct)
- **Key components**:
  - *User story*: high-level definition of a work request; just enough to estimate effort; from the user's
    perspective, what and why. Format: "As a <user> I want to <functionality> so that <motivation>."
  - *Sprint*: short iteration, usually **1-4 weeks** (practice question says 1-3); work set in sprint planning;
    review, adjust, repeat until feature-ready. Used in Scrum, not in e.g. Kanban.
  - *Stand-up*: daily, under 15 minutes ("daily Scrum"); standing keeps it short.
  - *Agile board*: tracks progress (whiteboard + sticky notes, Kanban board, PM software).
  - *Backlog*: requests from the intake system become outstanding stories in the backlog; story points
    estimated in planning; sprint planning moves stories from backlog into the sprint.
- **Agile steps**: project planning (goal, value; scope not unchangeable) → product roadmap (features
  built in sprints; product backlog) → release planning (features released at end of each sprint, unlike
  Waterfall's single implementation date). Scrum adds: sprint planning, daily stand-ups, sprint review and
  retrospective.
- Frameworks: Scrum (reflect on wins/losses) and Kanban (visuals to improve work in progress).

## 3. Scrum ceremonies (events)
- Four: **sprint planning** (before the sprint), **daily stand-up** (during), **sprint review** and
  **sprint retrospective** (after).
- *Sprint planning*: road map for the sprint; ~1-2 h for a 1-2 week sprint; team + PO + SM. Consult the
  backlog; estimate how many items fit existing resources. SM facilitates, PO clarifies requirements of
  backlog items, team defines work/effort.
- *Daily stand-up / daily Scrum*: ≤15 min, informal, start of day; tasks, goals, obstacles/roadblocks;
  accountability; can be remote.
- *Sprint review* ("iteration review"): with stakeholders (other teams, managers, executives); showcase
  what was done; positive; gather feedback; revision requests are normal.
- *Sprint retrospective*: last; team + SM + PO; successes, challenges, insights; ~1 h; improve process,
  no blame.
- An "impromptu stand-up" is NOT a ceremony.

## 4. Story points & burndown charts
- *Story*: simple explanation of a feature from the customer's perspective and how it benefits them.
- *Story points*: relative (comparative) unit estimating the effort to complete a backlog item/story,
  used **instead of hours**. Based on **amount of work, complexity, uncertainty/risk** (not hardware).
  4 points = twice a 2. Absolute numbers don't matter, ratios do. Vary by team and by member experience.
- Estimate by comparing to a previous similar story or, first time, a **baseline story** (circles example:
  B ≈ 2×A, C ≈ 4-5×A).
- Pitfalls: don't point small tasks easily estimated in time; **team effort, not one person**;
  **don't average** story points; don't let one variable dominate.
- Benefits (team): grasp requirements, don't over-plan, sustainable pace, estimate without committing to
  a timeframe. (Product owner): assess ROI, see technical risk of big items, forecast delivery.
- **Fibonacci**: each number = sum of previous two: 0, 1, 1, 2, 3, 5, 8, 13, 21, 34, 55, 89.
  Steps grow ~**60%** each; big numbers stay distinguishable (Mike Cohn: 1 kg vs 2 kg easy, 20 vs 21 kg hard).
  Few choices at the top (34 / 55 / 89) → easier consensus than 42 vs 46 vs 48 on a linear scale.
  No viable scale uses decimals. Linear scales (1,2,3… or 3,6,9…) are simpler; Fibonacci reflects growing
  uncertainty and encourages category thinking. Either can work; some teams use hybrids.
- **Burndown chart**: shows work remaining over time in a sprint/iteration.
  Y axis = work remaining (tickets, tasks, requirements, hours); X axis = time (to the deadline).
  *Ideal line*: straight, always negative slope, estimated from historical data.
  *Actual line*: real remaining work, usually not straight.
  Types: **sprint burndown** (work left in the iteration) and **product burndown** (work left in the project plan).
  Used by managers (high-level requirements) and developers (specific tasks).
  Uses: baseline planned vs actual, gap analysis, input to future sprint planning, reallocate resources.
  Build: sum remaining Sprint Backlog estimates each day. Example: 80 h over 5 days → ideal 80, 64, 48, 32, 16, 0
  (16 h/day). Actual remaining in the example: 80, 56, 40, 40, 32, 0 (day 3 no progress: flat line;
  behind ideal on days 3-4).

## 5. Waterfall
- Classic model; each phase completes and "spills" into the next; linear; each step fully done before the next.
- Original steps: **Requirements → Design → Implementation → Verification → Maintenance**.
  Variants: Idea phase, Planning + Analysis; Design split into **Logical** (independent of hardware/software)
  and **Physical** (specific technologies).
  Assumes all requirements can be gathered up front; user communication front-loaded into Requirements.
  Implementation = all code written (belongs to programmers). Verification = testing, meets customer
  expectations, then roll out. Maintenance = customer uses it; fix problems from bad requirements, design
  mistakes or changed user needs.
- Advantages: simple, easy to implement, clearly defined phases, works well for short projects.
- Disadvantages: not ideal for complex projects; time-consuming; product not testable until late →
  issues and technical debt; little customer involvement during development.
- Still preferred where: human life is at stake; safety/stability matter more than money and time;
  military/aircraft with fixed early requirements; high oversight/accountability (banking, healthcare,
  nuclear control). Not appropriate where time is a major factor. Big multi-year enterprise systems
  (CRM, HRMS, POS…) sometimes became redundant before finishing.

## 6. Agile vs Waterfall
- Agile: iterative, cyclic, collaborative: develop → review → feedback → approve (yes: implement/complete;
  no: record changes, adjust backlog/priorities) → next task or sprint.
- Waterfall: sequential, linear: requirements → design → implement → verify/QA → maintain.
- Waterfall pros: less coordination; clear dependencies; cost estimable once requirements are defined;
  better documentation; methodical design before code.
- Waterfall cons: harder to share work (specialized teams); time wasted in phase transitions; extra
  hiring for specialized phase teams; handoff communication overhead; weaker product ownership.
- Agile pros: faster feedback; problems found early; higher customer satisfaction; faster time to market;
  visibility/accountability; dedicated teams more productive over time; flexible value-focused prioritization.
- Agile cons: critical path / inter-project dependencies less clear; organizational learning curve;
  continuous deployment pipeline has technical and engineering costs.
- Choice depends on preference and the nature of the project.
