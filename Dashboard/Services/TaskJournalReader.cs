#nullable enable
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Workstation.Dashboard.Services;

public sealed record TaskSummary(
    string TaskId, string Kind, string Agents, string State, string? Reason, string Acceptance,
    DateTimeOffset? StartedAt, DateTimeOffset? EndedAt);

public sealed record TaskSnapshot(
    IReadOnlyList<TaskSummary> Tasks, int Total, bool JournalFound, string? Error, DateTimeOffset ReadAt);

/// <summary>
/// Read-only view of the JSONL task journals. Only the fields in <see cref="TaskSummary"/> leave this class,
/// because journals written by old versions can still contain prompts and replies.
/// </summary>
public sealed class TaskJournalReader(string workstationRoot)
{
    private const int MaxTasks = 50;
    private const long MaxBytes = 1024 * 1024;
    private static readonly UTF8Encoding StrictUtf8 = new(false, true);
    private static readonly Regex Label = new(@"\A[A-Za-z0-9_][A-Za-z0-9_ .-]{0,47}\z", RegexOptions.CultureInvariant);

    public TaskSnapshot Read()
    {
        var now = DateTimeOffset.UtcNow;
        var directory = Path.Combine(workstationRoot, ".workstation", "tasks");
        try
        {
            if (!Directory.Exists(directory)) return new([], 0, false, null, now);
            var files = new DirectoryInfo(directory).EnumerateFiles("*.jsonl")
                .Where(f => Guid.TryParseExact(Path.GetFileNameWithoutExtension(f.Name), "D", out _)
                    && !f.Attributes.HasFlag(FileAttributes.ReparsePoint))
                .OrderByDescending(f => f.LastWriteTimeUtc).ToList();
            var tasks = files.Take(MaxTasks).Select(ReadTask)
                .OrderByDescending(t => t.StartedAt ?? t.EndedAt ?? DateTimeOffset.MinValue).ToList();
            return new(tasks, files.Count, true, null, now);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException)
        {
            return new([], 0, true, "The task journal folder could not be read.", now);
        }
    }

    private TaskSummary ReadTask(FileInfo file)
    {
        var id = Path.GetFileNameWithoutExtension(file.Name).ToLowerInvariant();
        try
        {
            var task = Parse(id, file.FullName);
            if (task.State != "UNKNOWN") return task;
            if (HasActiveLease(id)) return task with { State = "RUNNING" };
            // The task may have finished between reading its journal and checking its lease.
            return Parse(id, file.FullName);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or JsonException
            or DecoderFallbackException or InvalidDataException)
        {
            return new(id, "Unknown", "—", "UNREADABLE", null, "—", null, null);
        }
    }

    private static TaskSummary Parse(string id, string path)
    {
        // Share everything so that reading never blocks the process writing the journal.
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        if (stream.Length > MaxBytes) throw new InvalidDataException();
        var bytes = new byte[stream.Length];
        var length = stream.ReadAtLeast(bytes, bytes.Length, throwOnEndOfStream: false);

        string kind = "Unknown", agents = "—", state = "UNKNOWN", acceptance = "—";
        string? reason = null;
        DateTimeOffset? started = null, ended = null;
        var start = bytes.AsSpan(0, length).StartsWith(Encoding.UTF8.Preamble) ? 3 : 0;
        while (start < length)
        {
            var newline = Array.IndexOf(bytes, (byte)'\n', start, length - start);
            var end = newline < 0 ? length : newline;
            try
            {
                using var json = JsonDocument.Parse(StrictUtf8.GetString(bytes, start, end - start));
                var root = json.RootElement;
                var type = Text(root, "Type");
                if (type is null || !string.Equals(Text(root, "TaskId"), id, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException();
                var data = root.TryGetProperty("Data", out var d) ? d : default;
                var time = DateTimeOffset.TryParse(Text(root, "Timestamp"), out var t) ? t : (DateTimeOffset?)null;
                state = "UNKNOWN"; // Only a task_completed event in last place ends a task.
                if (type is "task_started" or "task_completed")
                {
                    if (Text(data, "Channel") == "INTERNAL_EXECUTOR")
                    {
                        kind = "Executor";
                        agents = Safe(data, "Executor") ?? agents;
                    }
                    else if (data.ValueKind == JsonValueKind.Object && data.TryGetProperty("Providers", out var p))
                    {
                        kind = "Council";
                        var names = p.ValueKind == JsonValueKind.Array ? p.EnumerateArray().ToArray() : [p];
                        agents = string.Join(", ", names.Where(n => n.ValueKind == JsonValueKind.String)
                            .Select(n => n.GetString()!).Where(n => Label.IsMatch(n)));
                    }
                }
                if (type == "task_started") started = time;
                if (type == "task_completed")
                {
                    ended = time;
                    state = Text(data, "ExecutionStatus") is
                        ("PASS" or "FAIL" or "TIMEOUT" or "CANCELLED" or "BLOCKED") and var s ? s : "UNKNOWN";
                    reason = Safe(data, "Reason");
                    acceptance = Safe(data, "AcceptanceStatus") ?? acceptance;
                }
            }
            catch (Exception e) when (newline < 0 && e is (JsonException or DecoderFallbackException or InvalidDataException))
            {
                // An unterminated last line is a record still being written, or cut off by a crash.
                state = "UNKNOWN";
            }
            start = end + 1;
        }
        return new(id, kind, agents, state, reason, acceptance, started, ended);
    }

    /// <summary>A running task holds its lease open for writing, so a reader that refuses writers is turned away.</summary>
    private bool HasActiveLease(string id)
    {
        try
        {
            using var probe = new FileStream(Path.Combine(workstationRoot, ".workstation", "control", id, "active.json"),
                FileMode.Open, FileAccess.Read, FileShare.Read);
            return false;
        }
        catch (Exception e) when (e is FileNotFoundException or DirectoryNotFoundException)
        {
            return false;
        }
        catch (IOException e) when ((e.HResult & 0xffff) == 32)
        {
            return true;
        }
    }

    private static string? Text(JsonElement element, string name) =>
        element.ValueKind == JsonValueKind.Object && element.TryGetProperty(name, out var value)
            && value.ValueKind == JsonValueKind.String ? value.GetString() : null;

    private static string? Safe(JsonElement element, string name) =>
        Text(element, name) is { } text && Label.IsMatch(text) ? text : null;
}
