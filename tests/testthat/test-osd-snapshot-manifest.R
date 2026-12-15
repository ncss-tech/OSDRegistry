test_that("OSD snapshot archives the committed tree and identifies its commit", {
  repo <- tempfile("osd-snapshot-repo-")
  output_dir <- tempfile("osd-snapshot-output-")
  dir.create(repo)
  dir.create(output_dir)
  on.exit(unlink(c(repo, output_dir), recursive = TRUE), add = TRUE)

  run_git <- function(args) {
    result <- system2("git", args, stdout = TRUE, stderr = TRUE)
    status <- attr(result, "status")
    if (!is.null(status) && status != 0L)
      stop(paste(result, collapse = "\n"))
    result
  }

  run_git(c("-C", shQuote(repo), "init", "-q"))
  run_git(c("-C", shQuote(repo), "config", "user.name", shQuote("Snapshot Test")))
  run_git(c("-C", shQuote(repo), "config", "user.email", shQuote("snapshot@example.test")))

  osd_path <- file.path(repo, "OSD", "A", "ALPHA.txt")
  dir.create(dirname(osd_path), recursive = TRUE)
  writeLines(c("committed description", "committed second line"), osd_path)
  run_git(c("-C", shQuote(repo), "add", "OSD/A/ALPHA.txt"))
  run_git(c("-C", shQuote(repo), "commit", "-q", "-m", shQuote("Add OSD fixture")))
  commit_sha <- run_git(c("-C", shQuote(repo), "rev-parse", "HEAD"))

  writeLines("uncommitted description", osd_path)
  snapshot <- OSDRegistry:::build_osd_snapshot(
    commit_sha = commit_sha,
    repo_path = repo,
    output_dir = output_dir,
    date = as.Date("2026-12-15")
  )

  expect_match(commit_sha, "^[[:xdigit:]]{40}$")
  expect_equal(basename(snapshot$inner_zip), "OSD_2026-12-15.zip")
  expect_true(file.exists(snapshot$manifest))

  inner_files <- utils::unzip(snapshot$inner_zip, list = TRUE)$Name
  expect_true("OSD/A/ALPHA.txt" %in% inner_files)
  extracted <- tempfile("osd-snapshot-extracted-")
  dir.create(extracted)
  on.exit(unlink(extracted, recursive = TRUE), add = TRUE)
  utils::unzip(snapshot$inner_zip, files = "OSD/A/ALPHA.txt", exdir = extracted)
  expect_equal(
    readLines(file.path(extracted, "OSD", "A", "ALPHA.txt")),
    c("committed description", "committed second line")
  )

  manifest <- paste(readLines(snapshot$manifest, warn = FALSE), collapse = "")
  expect_match(manifest, '"repository":"ncss-tech/OSDRegistry"')
  expect_match(manifest, paste0('"commit_sha":"', commit_sha, '"'))
  expect_equal(snapshot$commit_sha, commit_sha)
})

test_that("OSD snapshot rejects an invalid commit SHA", {
  expect_error(
    OSDRegistry:::build_osd_snapshot(commit_sha = "not-a-full-sha"),
    "full 40-character commit SHA"
  )
})
