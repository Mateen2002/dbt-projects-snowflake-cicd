module.exports = async ({ github, context, core }) => {
  const minApprovals = parseInt(process.env.MIN_REQUIRED_APPROVALS || "1", 10);
  const requiredReviewersEnv =
    process.env.REQUIRED_REVIEWERS || "smdtech042,Mateen2002";
  const configuredReviewers = requiredReviewersEnv
    .split(",")
    .map((login) => login.trim())
    .filter(Boolean);

  const pullRequest = context.payload.pull_request;
  if (!pullRequest) {
    core.setFailed("Missing pull_request context.");
    return;
  }

  const pullNumber = pullRequest.number;
  const author = pullRequest.user.login;
  const headSha = pullRequest.head.sha;

  const designatedReviewers = configuredReviewers.filter(
    (login) => login.toLowerCase() !== author.toLowerCase()
  );

  if (designatedReviewers.length === 0) {
    core.setFailed(
      "No designated reviewers available for this PR (author is the only configured reviewer)."
    );
    return;
  }

  const { data: reviews } = await github.rest.pulls.listReviews({
    owner: context.repo.owner,
    repo: context.repo.repo,
    pull_number: pullNumber,
  });

  const latestReviewByUser = new Map();
  for (const review of reviews) {
    latestReviewByUser.set(review.user.login, review);
  }

  // Include the review that triggered this workflow run (API can lag behind the event).
  if (context.payload.review?.user?.login) {
    latestReviewByUser.set(
      context.payload.review.user.login,
      context.payload.review
    );
  }

  const approvers = [];
  for (const login of designatedReviewers) {
    const review = latestReviewByUser.get(login);
    if (
      review &&
      review.state === "APPROVED" &&
      review.commit_id === headSha
    ) {
      approvers.push(login);
    }
  }

  const approved = approvers.length >= minApprovals;
  core.setOutput("approved", approved ? "true" : "false");
  core.setOutput("approvers", approvers.join(", "));
  core.setOutput("approval_count", String(approvers.length));
  core.setOutput("min_approvals", String(minApprovals));
  core.setOutput(
    "required_reviewers",
    designatedReviewers.join(", ")
  );

  core.info(`Required reviewers: ${designatedReviewers.join(", ")}`);
  core.info(`Required approvals: ${minApprovals}`);
  core.info(
    `Current approvals on ${headSha.slice(0, 7)} (${approvers.length}): ${
      approvers.join(", ") || "none"
    }`
  );

  if (!approved) {
    core.warning(
      `Waiting for code review: ${approvers.length}/${minApprovals} approval(s) from designated reviewers. ` +
        "A designated reviewer must click Approve on the latest commit (comments do not count)."
    );
    core.setFailed(
      `At least ${minApprovals} approving review(s) required from designated reviewers ` +
        `(${designatedReviewers.join(", ")}). Currently ${approvers.length} valid approval(s) on the latest commit.`
    );
  } else {
    core.notice(
      `PR has ${approvers.length} required approval(s) from designated reviewers. Ready to merge.`
    );
  }
};
