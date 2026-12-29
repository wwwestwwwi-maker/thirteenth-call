#!/usr/bin/env python3
"""Validate story.json graph.

Note: route lengths are computed on the plain graph WITHOUT flag
conditions (nextIf edges are treated as always available), as a
simplification. Flag reachability of each ending must be reasoned
about separately from the choice sets.
"""
import json
import os
import sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "story.json")

ALLOWED_BG = {"bg_station", "bg_school", "bg_shrine", "bg_train", "bg_town",
              "bg_mirror", "cg_title", "cg_sister", "cg_conductor", "cg_dawn"}
ALLOWED_CHARS = {"misaki", "ren", "yuki", "conductor"}
ALLOWED_POS = {"left", "center", "right"}
ALLOWED_VARIANT = {"normal", "scared", "dark"}
ALLOWED_EFFECT = {"none", "glitch", "shake", "fade", "red", "rain"}


def outs(node):
    result = []
    if "next" in node:
        result.append(node["next"])
    for choice in node.get("choices", []):
        result.append(choice["next"])
    for cond in node.get("nextIf", []):
        result.append(cond["next"])
    return result


def words(node):
    return len(node.get("text", "").split())


def main():
    with open(PATH, encoding="utf-8") as f:
        story = json.load(f)
    nodes = story["nodes"]
    by_id = {}
    errors = []

    for node in nodes:
        if node["id"] in by_id:
            errors.append(f"duplicate id: {node['id']}")
        by_id[node["id"]] = node
        if node.get("bg") not in ALLOWED_BG:
            errors.append(f"{node['id']}: bad bg {node.get('bg')!r}")
        if node.get("effect", "none") not in ALLOWED_EFFECT:
            errors.append(f"{node['id']}: bad effect {node.get('effect')!r}")
        for char in node.get("chars", []):
            if char.get("id") not in ALLOWED_CHARS:
                errors.append(f"{node['id']}: bad char {char.get('id')!r}")
            if char.get("pos") not in ALLOWED_POS:
                errors.append(f"{node['id']}: bad pos {char.get('pos')!r}")
            if char.get("variant") not in ALLOWED_VARIANT:
                errors.append(f"{node['id']}: bad variant {char.get('variant')!r}")
            if char.get("id") == "conductor" and char.get("variant") != "dark":
                errors.append(f"{node['id']}: conductor must be variant dark")
        if "ending" in node and ("next" in node or "choices" in node):
            errors.append(f"{node['id']}: ending node must have no next/choices")

    start = story["start"]
    if start not in by_id:
        errors.append(f"start {start!r} not found")

    for node in nodes:
        for target in outs(node):
            if target not in by_id:
                errors.append(f"{node['id']}: dangling reference to {target!r}")

    endings = [n for n in nodes if "ending" in n]
    if len(endings) != 5:
        errors.append(f"expected exactly 5 endings, found {len(endings)}")

    # Reachability from start (plain graph, flags ignored).
    seen = set()
    queue = deque([start])
    while queue:
        uid = queue.popleft()
        if uid in seen or uid not in by_id:
            continue
        seen.add(uid)
        queue.extend(outs(by_id[uid]))
    unreachable = [n["id"] for n in nodes if n["id"] not in seen]
    if unreachable:
        errors.append(f"unreachable nodes: {unreachable}")

    choice_points = sum(1 for n in nodes if n.get("choices"))
    total_words = sum(words(n) for n in nodes)
    print(f"title: {story.get('title')}")
    print(f"nodes: {len(nodes)}")
    print(f"total words: {total_words}")
    print(f"choice points: {choice_points}")
    print(f"endings: {len(endings)}")
    print("routes computed on plain graph WITHOUT flag conditions "
          "(nextIf edges treated as always available)")

    sys.setrecursionlimit(100000)

    def shortest_to(target):
        # BFS by node count; among shortest, keep the fewest words seen.
        dist = {start: (1, words(by_id[start]))}
        queue = deque([start])
        while queue:
            uid = queue.popleft()
            d, w = dist[uid]
            for vid in outs(by_id[uid]):
                cand = (d + 1, w + words(by_id[vid]))
                if vid not in dist or cand < dist[vid]:
                    if vid not in dist:
                        queue.append(vid)
                    dist[vid] = cand
        return dist.get(target)

    def longest_to(target):
        memo = {}
        visiting = set()

        def dfs(uid):
            if uid == target:
                return (1, words(by_id[uid]))
            if uid in memo:
                return memo[uid]
            if uid in visiting:
                return None  # cycle guard; graph is expected to be a DAG
            visiting.add(uid)
            best = None
            for vid in outs(by_id[uid]):
                sub = dfs(vid)
                if sub is None:
                    continue
                cand = (sub[0] + 1, sub[1] + words(by_id[uid]))
                if best is None or cand > best:
                    best = cand
            visiting.discard(uid)
            memo[uid] = best
            return best

        return dfs(start)

    for end in endings:
        info = end["ending"]
        short = shortest_to(end["id"])
        long = longest_to(end["id"])
        print(f"- {info['id']}: {info['title']} "
              f"(final node {end['id']}) "
              f"shortest {short[0]} nodes / {short[1]} words; "
              f"longest {long[0]} nodes / {long[1]} words")

    if errors:
        print("VALIDATION FAILED:")
        for err in errors:
            print(" -", err)
        return 1
    print("VALIDATION OK: all references exist, all nodes reachable, "
          "exactly 5 endings")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
