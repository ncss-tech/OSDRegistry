build_osd_snapshot <- function(
    commit_sha,
    repo_path = ".",
    output_dir = getwd(),
    repository = "ncss-tech/OSDRegistry",
    date = Sys.Date()
) {
  if (!is.character(commit_sha) || length(commit_sha) != 1L ||
      is.na(commit_sha) || !grepl("^[[:xdigit:]]{40}$", commit_sha)) {
    stop("`commit_sha` must be a full 40-character commit SHA", call. = FALSE)
  }
  if (!is.character(repository) || length(repository) != 1L ||
      is.na(repository) || !grepl("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", repository)) {
    stop("`repository` must be an owner/name repository identity", call. = FALSE)
  }
  if (length(date) != 1L || is.na(as.Date(date))) {
    stop("`date` must be a single valid date", call. = FALSE)
  }

  repo_path <- normalizePath(repo_path, winslash = "/", mustWork = TRUE)
  output_dir <- normalizePath(output_dir, winslash = "/", mustWork = dir.exists(output_dir))
  if (!dir.exists(output_dir))
    dir.create(output_dir, recursive = TRUE)

  resolved_sha <- system2(
    "git",
    c("-C", shQuote(repo_path), "rev-parse", "--verify",
      shQuote(paste0(commit_sha, "^{commit}"))),
    stdout = TRUE,
    stderr = TRUE
  )
  git_status <- attr(resolved_sha, "status")
  if ((!is.null(git_status) && git_status != 0L) ||
      length(resolved_sha) != 1L ||
      !identical(tolower(resolved_sha), tolower(commit_sha))) {
    stop("`commit_sha` must identify a commit in `repo_path`", call. = FALSE)
  }
  resolved_sha <- tolower(resolved_sha)

  tree_archive <- tempfile(fileext = ".tar")
  tree_dir <- tempfile("osd-snapshot-tree-")
  dir.create(tree_dir)
  on.exit(unlink(c(tree_archive, tree_dir), recursive = TRUE), add = TRUE)

  archive_status <- system2(
    "git",
    c("-C", shQuote(repo_path), "archive", "--format=tar",
      "--output", shQuote(tree_archive), resolved_sha, "OSD"),
    stdout = TRUE,
    stderr = TRUE
  )
  archive_exit <- attr(archive_status, "status")
  if (!is.null(archive_exit) && archive_exit != 0L)
    stop("Could not archive the OSD tree from `commit_sha`", call. = FALSE)
  utils::untar(tree_archive, exdir = tree_dir)

  osd_dir <- file.path(tree_dir, "OSD")
  osd_files <- list.files(osd_dir, recursive = TRUE, full.names = FALSE)
  osd_files <- file.path("OSD", osd_files[!dir.exists(file.path(osd_dir, osd_files))])
  if (!length(osd_files))
    stop("The selected commit contains no files under `OSD`", call. = FALSE)

  inner_zip <- file.path(output_dir, sprintf("OSD_%s.zip", format(as.Date(date), "%Y-%m-%d")))
  manifest <- file.path(output_dir, "osd-snapshot-manifest.json")
  if (file.exists(inner_zip))
    unlink(inner_zip)

  zip_status <- local({
    previous_dir <- setwd(tree_dir)
    on.exit(setwd(previous_dir), add = TRUE)
    utils::zip(zipfile = inner_zip, files = osd_files)
  })
  if (!identical(as.integer(zip_status), 0L) || !file.exists(inner_zip))
    stop("Could not build the dated OSD ZIP from the committed tree", call. = FALSE)

  writeLines(
    sprintf('{"repository":"%s","commit_sha":"%s"}', repository, resolved_sha),
    manifest,
    useBytes = TRUE
  )

  list(
    inner_zip = inner_zip,
    manifest = manifest,
    commit_sha = resolved_sha,
    repository = repository
  )
}
