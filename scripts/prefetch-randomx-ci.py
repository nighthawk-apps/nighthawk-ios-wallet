#!/usr/bin/env python3
"""Prepare the locked RandomX commit for CI, using a local cache or known hosts."""

import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

PRIMARY = "https://codeberg.org/darkrenaissance/RandomX"
FALLBACK = "https://git.dark.fi/darkrenaissance/RandomX"


def locked_commit(lock):
    text = Path(lock).read_text()
    packages = re.split(r"(?m)^\[\[package\]\]\s*$", text)
    sources = []
    for package in packages:
        if re.search(r'(?m)^name = "randomx"\s*$', package):
            match = re.search(r'(?m)^source = "([^"]+)"\s*$', package)
            sources.append(match.group(1) if match else "")
    pattern = re.escape("git+" + PRIMARY) + r"\?rev=[0-9a-f]+#([0-9a-f]{40})"
    matches = [re.fullmatch(pattern, source) for source in sources]
    if not matches or not all(matches):
        raise SystemExit(f"Unexpected RandomX source in {lock}: {sources}")
    commits = {match.group(1) for match in matches}
    if len(commits) != 1:
        raise SystemExit(f"Multiple RandomX commits in {lock}")
    return commits.pop()


def run(args, timeout=120, check=True):
    process = subprocess.Popen(
        args, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, start_new_session=True,
    )
    try:
        out, err = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        process.communicate()
        raise subprocess.CalledProcessError(124, args, stderr=f"Timed out after {timeout}s")
    if check and process.returncode:
        raise subprocess.CalledProcessError(process.returncode, args, out, err)
    return process.returncode, out, err


def git(repo, *args, timeout=120, check=True):
    return run(["git", "--git-dir", str(repo), *args], timeout=timeout, check=check)


def verify(repo, commit):
    if not (repo / "HEAD").is_file():
        return False
    try:
        git(repo, "cat-file", "-e", commit + "^{commit}")
        git(repo, "fsck", "--strict", "--no-dangling", "--no-reflogs")
        _, branches, _ = git(repo, "for-each-ref", "--contains", commit,
                             "--format=%(refname)", "refs/heads")
        return bool(branches.strip())
    except subprocess.CalledProcessError as error:
        print(f"RandomX verification failed: {(error.stderr or '').strip()}",
              file=sys.stderr, flush=True)
        return False


def fetch(destination, commit):
    attempts = [
        (PRIMARY, False, 0),
        (PRIMARY, True, 5),
        (PRIMARY, True, 15),
        (FALLBACK, False, 0),
        (FALLBACK, True, 5),
    ]
    if destination.exists():
        shutil.rmtree(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    for url, http1, delay in attempts:
        if delay:
            time.sleep(delay)
        print(f"Fetching RandomX {commit} from {url}", file=sys.stderr, flush=True)
        with tempfile.TemporaryDirectory(prefix="randomx-", dir=destination.parent) as temp:
            repo = Path(temp) / "repo.git"
            run(["git", "init", "--bare", "--quiet", str(repo)])
            options = ["-c", "fetch.fsckObjects=true",
                       "-c", "maintenance.auto=false", "-c", "gc.auto=0",
                       "-c", "http.lowSpeedLimit=1024", "-c", "http.lowSpeedTime=30"]
            if http1:
                options += ["-c", "http.version=HTTP/1.1"]
            try:
                git(repo, *options, "fetch", "--no-tags", url,
                    "+refs/heads/*:refs/heads/*", timeout=90)
                if verify(repo, commit):
                    git(repo, "update-ref", "--no-deref", "HEAD", commit)
                    os.replace(repo, destination)
                    return
                print(f"{url} did not provide a valid copy of {commit}",
                      file=sys.stderr, flush=True)
            except subprocess.CalledProcessError as error:
                print(f"Fetching RandomX failed: {(error.stderr or str(error)).strip()}",
                      file=sys.stderr, flush=True)
    raise SystemExit(f"Could not obtain locked RandomX commit {commit}")


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: prefetch-randomx-ci.py CARGO_LOCK CACHE_DIRECTORY")
    commit = locked_commit(sys.argv[1])
    destination = Path(sys.argv[2]).expanduser().resolve()
    env_file = os.environ.get("GITHUB_ENV")
    if not env_file:
        raise SystemExit("GITHUB_ENV is required")
    if verify(destination, commit):
        print(f"Using cached RandomX commit {commit}", file=sys.stderr, flush=True)
    else:
        fetch(destination, commit)

    count = int(os.environ.get("GIT_CONFIG_COUNT", "0"))
    with open(env_file, "a") as env:
        env.write(f"GIT_CONFIG_KEY_{count}=url.{destination.as_uri()}.insteadOf\n")
        env.write(f"GIT_CONFIG_VALUE_{count}={PRIMARY}\n")
        env.write(f"GIT_CONFIG_COUNT={count + 1}\n")
        env.write("CARGO_NET_GIT_FETCH_WITH_CLI=true\n")
    print(f"RandomX {commit} is ready for Cargo", file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
