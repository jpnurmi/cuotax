// SPDX-License-Identifier: MIT

using System.Net;
using System.Reflection;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace CuotaX;

internal readonly record struct UpdateCheckResult(bool Confirmed, string? Tag)
{
    internal static UpdateCheckResult Unknown => new(false, null);
    internal static UpdateCheckResult Current => new(true, null);
    internal static UpdateCheckResult Available(string tag) => new(true, tag);
}

internal sealed class UpdateChecker : IDisposable
{
    private const string ApiUrl = "https://api.github.com/repos/jpnurmi/cuotax";

    private readonly HttpClient _client;
    private readonly string? _buildCommit;

    internal UpdateChecker(HttpClient? client = null, string? buildCommit = null)
    {
        _client = client ?? new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        _buildCommit = buildCommit ?? Assembly.GetExecutingAssembly()
            .GetCustomAttributes<AssemblyMetadataAttribute>()
            .FirstOrDefault(attribute => attribute.Key == "BuildCommit")
            ?.Value;
    }

    internal async Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default)
    {
        if (!IsCommit(_buildCommit))
        {
            return UpdateCheckResult.Unknown;
        }

        using var releaseRequest = CreateRequest($"{ApiUrl}/releases/latest");
        using var releaseResponse = await _client.SendAsync(releaseRequest, cancellationToken);
        if (releaseResponse.StatusCode == HttpStatusCode.NotFound)
        {
            return UpdateCheckResult.Current;
        }
        if (!releaseResponse.IsSuccessStatusCode)
        {
            return UpdateCheckResult.Unknown;
        }

        var tag = LatestReleaseTag(
            await releaseResponse.Content.ReadAsStringAsync(cancellationToken)
        );
        if (tag is null)
        {
            return UpdateCheckResult.Unknown;
        }

        using var compareRequest = CreateRequest(
            $"{ApiUrl}/compare/{_buildCommit}...{Uri.EscapeDataString(tag)}"
        );
        using var compareResponse = await _client.SendAsync(compareRequest, cancellationToken);
        if (!compareResponse.IsSuccessStatusCode)
        {
            return UpdateCheckResult.Unknown;
        }

        var update = ParseUpdate(await compareResponse.Content.ReadAsStringAsync(cancellationToken));
        return update switch
        {
            true => UpdateCheckResult.Available(tag),
            false => UpdateCheckResult.Current,
            null => UpdateCheckResult.Unknown,
        };
    }

    internal static string? LatestReleaseTag(string json)
    {
        try
        {
            var tag = JsonSerializer.Deserialize<Release>(json)?.TagName;
            return string.IsNullOrEmpty(tag) ? null : tag;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    internal static bool? ParseUpdate(string json)
    {
        try
        {
            var comparison = JsonSerializer.Deserialize<Comparison>(json);
            if (comparison is not { Status: not null, AheadBy: not null })
            {
                return null;
            }
            return comparison.Status == "ahead" && comparison.AheadBy.GetValueOrDefault() > 0;
        }
        catch (JsonException)
        {
            return null;
        }
    }

    internal static bool HasUpdate(string json) => ParseUpdate(json) == true;

    public void Dispose() => _client.Dispose();

    private static HttpRequestMessage CreateRequest(string url)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.Add("Accept", "application/vnd.github+json");
        request.Headers.Add("User-Agent", "CuotaX");
        return request;
    }

    private static bool IsCommit(string? value) =>
        value is { Length: 40 }
        && value.All(character => character is >= '0' and <= '9' or >= 'a' and <= 'f');

    private sealed record Release([property: JsonPropertyName("tag_name")] string? TagName);

    private sealed record Comparison(
        [property: JsonPropertyName("status")] string? Status,
        [property: JsonPropertyName("ahead_by")] int? AheadBy
    );
}
