# Procedure: break the plan into topics

You have a design (`thoughts/plan-<subject>.md`, from
`~/.claude/skills/team/references/procedures/superplan.md`). Now turn the epic into topics
and assign them. You do this **with the user**, aligning the breakdown and the order — never
the implementation; how each topic is built is its holder's call, with the user, later.

Trigger: the user says "break down the plan into topics." Manager.

## What a topic is

Each topic is one conversation with the user and ends in something the user can verify,
tests included; code and its tests are never split apart.

How many PRs a topic takes, and where they split, the holder settles with the user while
working the topic.

Do **not** split one feature into a "backend" topic and a "frontend" topic, or a "code" topic
and a "tests" topic: that forces someone to integrate and test separate pieces afterward.
When a topic spans specialties, one holder still owns the whole of it.

## Build the queue

1. **Cut by conversation.** Work with nothing to ask the user is a task, not a topic.
2. **Sketch what each topic touches.** A rough list of the files and modules each one hits.
   Collisions drive the ordering.
3. **Give each topic a `depends-on` list.** A logical dependency and a file collision (the
   later writer waits) collapse into that one list.
4. **Concurrency falls out of the list.** Topics whose dependencies are met can be held at
   the same time; you do not schedule beyond that.

The queue lives in the "In flight" section of `notes-*.md`: what is next, in order, with
each topic's `depends-on`.
Which topics are held now, and by whom, comes from `list-topics.sh`; finished ones leave the
queue and the notes.

## Assign

When a topic's dependencies are met, write it up (`thoughts/topic-<name>.md`, see
`~/.claude/skills/team/references/procedures/topics.md`) and assign it to an idle worker, or
take it yourself — see "Assign a topic" in `~/.claude/skills/team/references/roles/manager.md`.

## Verify against the plan

As topics finish, compare the work back to `thoughts/plan-<subject>.md`. Where the work shows
the design was wrong or incomplete, iterate **both** the plan and the queue with the user.
The plan is the standing source of truth for the design; keep it accurate.
