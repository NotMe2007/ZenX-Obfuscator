import { Check, Copy, ExternalLink, KeyRound, Loader2, Upload } from "lucide-react"
import { useEffect, useState } from "react"
import { toast } from "sonner"

import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Switch } from "@/components/ui/switch"
import { writeClipboard } from "@/lib/clipboard"
import {
  DEFAULT_GIST_FILE_NAME,
  GistError,
  NEW_TOKEN_URL,
  createGist,
  dropLegacyToken,
  forgetToken,
  loadSavedToken,
  normalizeToken,
  saveToken,
  type GistUpload,
} from "@/lib/gist"

interface GistDialogProps {
  open: boolean
  onOpenChange: (open: boolean) => void
  /** The obfuscated script to upload. */
  output: string
}

type LastUpload = { output: string; upload: GistUpload }

export function GistDialog({ open, onOpenChange, output }: GistDialogProps) {
  // Older versions kept a remembered token in localStorage; it isn't used any more.
  useEffect(() => dropLegacyToken(), [])
  const [savedToken, setSavedToken] = useState(() => loadSavedToken())
  const [tokenInput, setTokenInput] = useState("")
  const [changingToken, setChangingToken] = useState(false)
  const [remember, setRemember] = useState(() => loadSavedToken() !== "")
  const [fileName, setFileName] = useState(DEFAULT_GIST_FILE_NAME)
  const [isPublic, setIsPublic] = useState(false)
  const [uploading, setUploading] = useState(false)
  const [error, setError] = useState("")
  const [lastUpload, setLastUpload] = useState<LastUpload | null>(null)
  const [copied, setCopied] = useState(false)

  // A finished upload only belongs to the output it was made from.
  const result = lastUpload && lastUpload.output === output ? lastUpload.upload : null
  const showTokenInput = savedToken === "" || changingToken

  useEffect(() => {
    if (open) {
      setError("")
      setCopied(false)
    }
  }, [open])

  async function upload() {
    if (uploading) {
      return
    }
    const token = showTokenInput ? normalizeToken(tokenInput) : savedToken
    setError("")
    setUploading(true)
    try {
      const upload = await createGist({ token, content: output, fileName, isPublic })
      if (remember) {
        if (saveToken(token)) {
          setSavedToken(token)
        }
      } else {
        forgetToken()
        setSavedToken("")
      }
      setChangingToken(false)
      // Keep a token the user chose not to save in memory only, so a second upload this visit works.
      setTokenInput(remember ? "" : token)
      setLastUpload({ output, upload })
      toast.success("Gist created")
    } catch (caught) {
      setError(caught instanceof GistError ? caught.message : "Something went wrong. Try again.")
    } finally {
      setUploading(false)
    }
  }

  function forget() {
    forgetToken()
    setSavedToken("")
    setTokenInput("")
    setRemember(false)
    setChangingToken(false)
    toast("Token removed")
  }

  async function copyLoadstring() {
    if (!result) {
      return
    }
    if (await writeClipboard(result.loadstring)) {
      setCopied(true)
      window.setTimeout(() => setCopied(false), 1200)
    } else {
      toast.error("Could not copy. Select the line and copy it by hand.")
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="max-h-[90vh] overflow-y-auto sm:max-w-xl">
        <DialogHeader>
          <DialogTitle>Get a loadstring</DialogTitle>
          <DialogDescription>
            Saves the obfuscated script as a gist on your own GitHub account, then gives you one line that loads it. Paste that line into your executor.
          </DialogDescription>
        </DialogHeader>

        {result ? (
          <div className="space-y-3">
            <Label htmlFor="gist-loadstring">Your loadstring</Label>
            <textarea
              id="gist-loadstring"
              readOnly
              rows={4}
              value={result.loadstring}
              onFocus={(event) => event.currentTarget.select()}
              className="w-full resize-none rounded-md border border-input bg-card px-3 py-2 font-mono text-xs break-all outline-none focus-visible:border-ring focus-visible:ring-[3px] focus-visible:ring-ring/50"
            />
            <Button onClick={copyLoadstring} aria-label="Copy loadstring" className="w-full">
              {copied ? <Check /> : <Copy />}
              {copied ? "Copied" : "Copy loadstring"}
            </Button>
            <p className="text-xs text-muted-foreground">
              It downloads the obfuscated script, never your source. Anyone who has this line can run it. To turn it off, delete the gist on GitHub.{" "}
              <a href={result.htmlUrl} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 underline">
                Open gist
                <ExternalLink className="size-3" />
              </a>
            </p>
            <DialogFooter>
              <Button variant="outline" onClick={() => setLastUpload(null)}>
                Upload again
              </Button>
              <Button onClick={() => onOpenChange(false)}>Done</Button>
            </DialogFooter>
          </div>
        ) : (
          <div className="space-y-4">
            {showTokenInput ? (
              <div className="space-y-2">
                <Label htmlFor="gist-token">GitHub token</Label>
                <ol className="list-decimal space-y-1 pl-5 text-xs text-muted-foreground">
                  <li>
                    <a href={NEW_TOKEN_URL} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 font-medium text-foreground underline">
                      Make a token on GitHub
                      <ExternalLink className="size-3" />
                    </a>{" "}
                    (the page opens with only the Gists permission ticked).
                  </li>
                  <li>Scroll down, press Generate token, and copy it.</li>
                  <li>Paste it here.</li>
                </ol>
                <Input
                  id="gist-token"
                  type="password"
                  autoComplete="off"
                  spellCheck={false}
                  placeholder="github_pat_..."
                  value={tokenInput}
                  onChange={(event) => setTokenInput(event.target.value)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter") {
                      void upload()
                    }
                  }}
                />
                <div className="flex items-center gap-2">
                  <Switch id="gist-remember" checked={remember} onCheckedChange={setRemember} />
                  <Label htmlFor="gist-remember" className="text-sm font-normal">
                    Remember until I close this tab
                  </Label>
                </div>
                <p className="text-xs text-muted-foreground">
                  Your token is only sent to GitHub (api.github.com). There is no ZenX server. It is never saved for good: with the switch on it is kept until you close this tab. A classic token with the gist scope works too.
                </p>
              </div>
            ) : (
              <div className="flex flex-wrap items-center justify-between gap-2 rounded-md border bg-card px-3 py-2 text-sm">
                <span className="inline-flex items-center gap-2">
                  <KeyRound className="size-4 text-muted-foreground" aria-hidden="true" />
                  Your token is kept until you close this tab.
                </span>
                <span className="flex gap-2">
                  <Button size="sm" variant="outline" className="h-7 px-2 text-xs" onClick={() => setChangingToken(true)}>
                    Use another
                  </Button>
                  <Button size="sm" variant="outline" className="h-7 px-2 text-xs" onClick={forget}>
                    Forget token
                  </Button>
                </span>
              </div>
            )}

            <div className="space-y-1.5">
              <Label htmlFor="gist-file-name">File name</Label>
              <Input id="gist-file-name" value={fileName} onChange={(event) => setFileName(event.target.value)} spellCheck={false} />
            </div>

            <div className="space-y-1">
              <div className="flex items-center gap-2">
                <Switch id="gist-public" checked={isPublic} onCheckedChange={setIsPublic} />
                <Label htmlFor="gist-public" className="text-sm font-normal">
                  Public gist
                </Label>
              </div>
              <p className="text-xs text-muted-foreground">
                Off: a secret gist. It is not listed on your profile, but anyone with the link can still open it. On: it also shows on your GitHub profile.
              </p>
            </div>

            {error ? (
              <p role="alert" className="rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm text-destructive">
                {error}
              </p>
            ) : null}

            <DialogFooter>
              <Button onClick={() => void upload()} disabled={uploading || !output.trim()}>
                {uploading ? <Loader2 className="animate-spin" /> : <Upload />}
                {uploading ? "Uploading" : "Upload and get loadstring"}
              </Button>
            </DialogFooter>
          </div>
        )}
      </DialogContent>
    </Dialog>
  )
}
