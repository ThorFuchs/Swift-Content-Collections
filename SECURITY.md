# Security policy

## Supported versions

No version has been released yet. After 1.0.0, security fixes go into the latest 1.x
release.

## Reporting a vulnerability

Please report vulnerabilities privately through GitHub: open the repository's
**Security** tab and choose **Report a vulnerability**. Do not open a public issue.

Include the affected revision or version, a minimal content tree or manifest that shows
the problem, and what you expected to happen.

## Scope

Content Collections reads files from a content root and enforces finite limits on file
sizes, entry counts and preparation work. Reports are especially welcome for:

- reading files outside the content root or the declared sources;
- a limit in `ContentLimits` or `ContentMaterializationLimits` that can be exceeded;
- a failed load that publishes a partial snapshot;
- error messages that reveal absolute paths.

The trust model is described in [SPEC §9.3](Documentation/SPEC.md#93-native-single-collection-materialization)
and [§11](Documentation/SPEC.md#11-limits): the file system is assumed to be trusted and
not changed adversarially during a load. HTML produced from Markdown that a host marks as
trusted is not sanitized.
