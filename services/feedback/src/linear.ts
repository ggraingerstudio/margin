import { issueDescription, issueTitle } from "./issue";
import type { Report, Screenshot } from "./report";

export interface LinearConfig {
  LINEAR_API_KEY: string;
  LINEAR_TEAM_ID: string;
  LINEAR_PROJECT_ID?: string;
  LINEAR_FEEDBACK_LABEL_ID?: string;
  LINEAR_BUG_LABEL_ID?: string;
  LINEAR_IDEA_LABEL_ID?: string;
  LINEAR_API_URL?: string;
}

const timeout = 15_000;

export async function fileIssue(config: LinearConfig, report: Report): Promise<void> {
  const screenshotURL = report.screenshot && (await upload(config, report.screenshot));
  const kindLabel = { bug: config.LINEAR_BUG_LABEL_ID, idea: config.LINEAR_IDEA_LABEL_ID, question: undefined };

  try {
    const data = await send<{ issueCreate: { success: boolean } }>(
      config,
      `mutation($input: IssueCreateInput!) { issueCreate(input: $input) { success } }`,
      {
        input: {
          id: report.id,
          teamId: config.LINEAR_TEAM_ID,
          projectId: config.LINEAR_PROJECT_ID || undefined,
          labelIds: [config.LINEAR_FEEDBACK_LABEL_ID, kindLabel[report.kind]].filter(Boolean),
          title: issueTitle(report),
          description: issueDescription(report, screenshotURL),
        },
      },
    );
    if (!data.issueCreate.success) throw new Error("Linear did not create the issue");
  } catch (error) {
    // An earlier attempt may have created it and lost the answer.
    if (!(await issueExists(config, report.id))) throw error;
  }
}

/**
 * Sets the issue's team to the team it is already in, which only works if the issue is there.
 * An update, because the key can create and update issues but can't read them.
 */
async function issueExists(config: LinearConfig, id: string): Promise<boolean> {
  try {
    const data = await send<{ issueUpdate: { success: boolean } }>(
      config,
      `mutation($id: String!, $input: IssueUpdateInput!) { issueUpdate(id: $id, input: $input) { success } }`,
      { id, input: { teamId: config.LINEAR_TEAM_ID } },
    );
    return data.issueUpdate.success;
  } catch {
    return false;
  }
}

interface UploadFile {
  uploadUrl: string;
  assetUrl: string;
  headers: { key: string; value: string }[];
}

async function upload(config: LinearConfig, screenshot: Screenshot): Promise<string> {
  const data = await send<{ fileUpload: { uploadFile: UploadFile | null } }>(
    config,
    `mutation($contentType: String!, $filename: String!, $size: Int!) {
      fileUpload(contentType: $contentType, filename: $filename, size: $size) {
        uploadFile { uploadUrl assetUrl headers { key value } }
      }
    }`,
    {
      contentType: screenshot.type,
      filename: screenshot.type === "image/png" ? "screenshot.png" : "screenshot.jpg",
      size: screenshot.bytes.byteLength,
    },
  );
  const file = data.fileUpload.uploadFile;
  if (!file) throw new Error("Linear did not accept the screenshot");

  const headers = new Headers({ "content-type": screenshot.type });
  for (const { key, value } of file.headers) headers.set(key, value);
  const response = await fetch(file.uploadUrl, {
    method: "PUT",
    headers,
    body: screenshot.bytes,
    signal: AbortSignal.timeout(timeout),
  });
  if (!response.ok) throw new Error(`Screenshot upload failed with ${response.status}`);
  return file.assetUrl;
}

async function send<T>(config: LinearConfig, query: string, variables: object): Promise<T> {
  const response = await fetch(config.LINEAR_API_URL || "https://api.linear.app/graphql", {
    method: "POST",
    headers: { "content-type": "application/json", authorization: config.LINEAR_API_KEY },
    body: JSON.stringify({ query, variables }),
    signal: AbortSignal.timeout(timeout),
  });
  const result = (await response.json()) as { data?: T; errors?: unknown[] };
  if (!response.ok || result.errors?.length || !result.data) throw new Error(`Linear answered ${response.status}`);
  return result.data;
}
