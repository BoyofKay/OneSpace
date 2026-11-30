#!/usr/bin/env python3
"""PreToolUse guard for Claude Code: turns this repository's AGENTS.md rules
into checks that run before a tool call (owner decision, 30 Nov 2026).

  deny -> the call is blocked (rules agents must never break)
  ask  -> the owner is asked to confirm in the permission prompt

The rules for THIS repository are in RULES below. Standard library only; any
error lets the call through (a broken guard must never stop normal work).
"""
import json
import os
import re
import sys

RULES = {'bash': [('deny',
           'gh\\s+repo\\s+edit\\b[^\\n]*--visibility',
           'AGENTS.md: agents never change repository visibility. Ask the owner to change it.'),
          ('deny',
           'gh\\s+api\\b(?=[^\\n]*(?:-X|--method)\\s*PATCH)(?=[^\\n]*\\b(?:visibility|private)\\b)',
           'AGENTS.md: agents never change repository visibility. Ask the owner to change it.'),
          ('ask',
           'gh\\s+workflow\\s+run\\b[^\\n]*(android-play|ios-testflight|ios-build|prod-db-upgrade|db-backup)|actions/workflows/(android-play|ios-testflight|ios-build|prod-db-upgrade|db-backup)\\.yml/dispatches',
           'Production build, store upload or Production database operation: needs the authorized release '
           'gate (PROJECT_BOOK §2).'),
          ('ask',
           'actions/workflows/[\\w.-]+/dispatches|gh\\s+workflow\\s+run\\b',
           'Starts a GitHub Actions run: check the repo visibility and the Actions budget first (AGENTS.md '
           'cost rules).'),
          ('ask',
           'git\\s+push\\b[^\\n]*(--tags|refs/tags/|\\bapproved-)',
           'Approval tags mark the owner-accepted release; the owner creates them.'),
          ('deny',
           'git\\s+push\\b[^\\n]*(\\s--force\\b|\\s-f\\b|\\s\\+\\S)',
           'Never force-push shared branches.')],
 'files': [('ask',
            '^release/(READY_TO_BUILD|PRODUCTION_READY_TO_BUILD)\\.md$',
            'Release marker: on main this starts a QA or Production build. Do not touch it during '
            'development (AGENTS.md).'),
           ('ask',
            '^docs/PROJECT_BOOK\\.md$',
            'Project book: dated decisions are never deleted; replaced ones are marked "OVERRIDDEN by Dnn '
            '(date)".')],
 'existing_files': [('ask',
                     '^supabase/schema/\\d{4}_[^/]+\\.sql$',
                     'This migration may already be applied to QA or Production. Add a new numbered file '
                     'instead of editing it.')],
 'supabase': [('ask',
               'letcgxbnblohhfyeuigz',
               ('apply_migration',
                'execute_sql',
                'deploy_edge_function',
                'create_edge_function_secret',
                'create_branch',
                'delete_branch',
                'merge_branch',
                'reset_branch',
                'rebase_branch',
                'pause_project',
                'restore_project'),
               'OneSpace PRODUCTION (Frankfurt): needs explicit owner approval. QA first; never apply a '
               'migration to Production only to test it.')]}


def decide(event):
    tool = event.get('tool_name', '')
    data = event.get('tool_input') or {}
    root = os.environ.get('CLAUDE_PROJECT_DIR') or os.getcwd()

    if tool == 'Bash':
        cmd = data.get('command', '')
        for kind, pattern, reason in RULES.get('bash', []):
            if re.search(pattern, cmd, re.I | re.S):
                return kind, reason

    if tool in ('Edit', 'Write', 'MultiEdit', 'NotebookEdit'):
        path = data.get('file_path') or data.get('notebook_path') or ''
        rel = os.path.relpath(path, root) if os.path.isabs(path) else path
        rel = rel.replace(os.sep, '/')
        for kind, pattern, reason in RULES.get('files', []):
            if re.search(pattern, rel):
                return kind, reason
        for kind, pattern, reason in RULES.get('existing_files', []):
            if re.search(pattern, rel) and os.path.exists(os.path.join(root, rel)):
                return kind, reason

    low = tool.lower()
    if 'supabase' in low:
        action = low.rsplit('__', 1)[-1]
        project = str(data.get('project_id') or data.get('project_ref') or '')
        for kind, ref, actions, reason in RULES.get('supabase', []):
            if project == ref and action in actions:
                return kind, reason
    return None


def main():
    try:
        event = json.load(sys.stdin)
        result = decide(event)
    except Exception:
        return 0
    if result:
        kind, reason = result
        print(json.dumps({'hookSpecificOutput': {
            'hookEventName': 'PreToolUse',
            'permissionDecision': kind,
            'permissionDecisionReason': reason,
        }}))
    return 0


if __name__ == '__main__':
    sys.exit(main())
