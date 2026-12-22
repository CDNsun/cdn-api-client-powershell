using namespace System.Net.Http
using namespace System.Text

class CdnApiException : System.Exception {
    [int] $StatusCode
    [object] $Body

    CdnApiException([string] $message, [int] $statusCode, [object] $body) : base($message) {
        $this.StatusCode = $statusCode
        $this.Body = $body
    }
}

class CdnApiClient {
    hidden static [HttpClient] $Http
    hidden [securestring] $Authorization

    static CdnApiClient() {
        $handler = [HttpClientHandler]::new()
        $handler.AllowAutoRedirect = $false
        $handler.UseCookies = $false
        [CdnApiClient]::Http = [HttpClient]::new($handler)
        [CdnApiClient]::Http.Timeout = [timespan]::FromSeconds(30)
    }

    CdnApiClient([string] $username, [string] $password) {
        if (!$username -or $username.Contains(':') -or !$password) {
            throw [ArgumentException]::new('Invalid CDNsun API credentials')
        }
        $bytes = [Encoding]::UTF8.GetBytes("${username}:$password")
        $token = [Convert]::ToBase64String($bytes)
        $this.Authorization = [Net.NetworkCredential]::new('', $token).SecurePassword
    }

    [object] Get([object] $path) {
        return $this.Request('GET', $path, [Type]::Missing)
    }

    [object] Get([object] $path, [object] $data) {
        return $this.Request('GET', $path, $data)
    }

    [object] Post([object] $path) {
        return $this.Request('POST', $path, [Type]::Missing)
    }

    [object] Post([object] $path, [object] $data) {
        return $this.Request('POST', $path, $data)
    }

    [object] Put([object] $path) {
        return $this.Request('PUT', $path, [Type]::Missing)
    }

    [object] Put([object] $path, [object] $data) {
        return $this.Request('PUT', $path, $data)
    }

    [object] Delete([object] $path) {
        return $this.Request('DELETE', $path, [Type]::Missing)
    }

    [object] Delete([object] $path, [object] $data) {
        return $this.Request('DELETE', $path, $data)
    }

    hidden static [string] Query([object] $data) {
        if ($data -isnot [Collections.IDictionary]) {
            throw [ArgumentException]::new('Expected a hashtable of query parameters')
        }
        $pairs = foreach ($entry in $data.GetEnumerator()) {
            $name = [string] $entry.Key
            if ($entry.Value -is [Collections.IList]) { $name += '[]' }
            $key = [uri]::EscapeDataString($name)
            if ($null -eq $entry.Value) {
                throw [ArgumentException]::new('Invalid CDNsun query parameter')
            }
            foreach ($item in $entry.Value) {
                if ($item -is [bool]) {
                    $value = $item.ToString().ToLowerInvariant()
                } elseif ($item -is [string] -or $item -is [decimal] -or $item -is [bigint] -or
                          ($null -ne $item -and $item.GetType().IsPrimitive -and [double]::IsFinite($item))) {
                    $value = [string] $item
                } else {
                    throw [ArgumentException]::new('Invalid CDNsun query parameter')
                }
                $key + '=' + [uri]::EscapeDataString($value)
            }
        }
        return $pairs -join '&'
    }

    hidden [object] Request([string] $method, [object] $path, [object] $data) {
        if ($path -isnot [string] -or !$path -or $path -match '[:\\#?%\s\p{Cc}]|(?:^|/)\.{0,2}(?:/|$)') {
            throw [ArgumentException]::new('Invalid CDNsun API resource')
        }
        $url = 'https://cdnsun.com/api/' + $path
        $bytes = [byte[]]::new(0)
        if (![object]::ReferenceEquals($data, [Type]::Missing)) {
            if ($method -eq 'GET') {
                $query = [CdnApiClient]::Query($data)
                if ($query) { $url += '?' + $query }
            } else {
                $json = ConvertTo-Json -InputObject $data -Depth 100 -Compress -WarningAction Stop -ErrorAction Stop
                $bytes = [Encoding]::UTF8.GetBytes($json)
            }
        }

        $request = [HttpRequestMessage]::new([HttpMethod]::Parse($method), $url)
        $response = $null
        try {
            $token = [Net.NetworkCredential]::new('', $this.Authorization).Password
            $request.Headers.Authorization = [Headers.AuthenticationHeaderValue]::new('Basic', $token)
            $request.Headers.Accept.ParseAdd('application/json')
            $request.Content = [ByteArrayContent]::new($bytes)
            $request.Content.Headers.ContentType = 'application/json'
            $response = [CdnApiClient]::Http.SendAsync($request).GetAwaiter().GetResult()
            if ($response.StatusCode -eq 204) { return $null }
            $content = $response.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
            return [CdnApiClient]::Decode([int] $response.StatusCode, $content)
        } finally {
            if ($null -ne $response) { $response.Dispose() }
            $request.Dispose()
        }
    }

    hidden static [object] Decode([int] $status, [byte[]] $content) {
        $failed = $status -lt 200 -or $status -ge 300
        $body = $null
        try {
            $json = [UTF8Encoding]::new($false, $true).GetString($content)
            # ConvertFrom-Json alone accepts non-JSON input such as comments.
            $null = [Text.Json.JsonElement]::Parse($json, [Text.Json.JsonDocumentOptions]@{ MaxDepth = 1024 })
            $body = ConvertFrom-Json -InputObject $json -AsHashtable -DateKind String -NoEnumerate -ErrorAction Stop
        } catch {
            if (!$failed) { throw [FormatException]::new('Invalid JSON in CDNsun response') }
        }

        $message = 'CDNsun API error'
        if ($body -is [Collections.IDictionary]) {
            $code = $body['response_code']
            $numeric = $code -is [long] -or $code -is [double] -or $code -is [bigint]
            $failed = $failed -or [object]::Equals($body['status'], 'error') -or ($numeric -and $code -ge 400)
            if ($body['message'] -is [string]) { $message = $body['message'] }
        }
        if ($failed) { throw [CdnApiException]::new($message, $status, $body) }
        return $body
    }
}
