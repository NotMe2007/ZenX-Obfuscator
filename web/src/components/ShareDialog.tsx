import { TriangleAlert } from "lucide-react"

import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"

interface ShareDialogProps {
  open: boolean
  onOpenChange: (open: boolean) => void
  onConfirm: () => void
}

/** Shown before a share link is copied: the link carries the original script. */
export function ShareDialog({ open, onOpenChange, onConfirm }: ShareDialogProps) {
  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="sm:max-w-md">
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2">
            <TriangleAlert className="size-4 text-amber-500" aria-hidden="true" />
            This link contains your original script
          </DialogTitle>
          <DialogDescription>
            A share link stores your unprotected source code in the link itself. It is only encoded, not encrypted, so
            anyone who gets the link can read your script. To give someone the protected version, copy or download the
            obfuscated output instead.
          </DialogDescription>
        </DialogHeader>
        <DialogFooter>
          <Button variant="outline" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button
            onClick={() => {
              onOpenChange(false)
              onConfirm()
            }}
          >
            Copy link anyway
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
