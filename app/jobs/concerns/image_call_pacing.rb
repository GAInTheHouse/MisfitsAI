# frozen_string_literal: true

# Runs this job later when an image call would land inside Google's per-minute cap.
# Returning leaves the draft, garment, or portrait pending, so the screen keeps its spinner.
module ImageCallPacing
  private

  def defer_image_call?
    wait = Ai::ImageCallPacer.wait_remaining
    return false unless wait.positive?

    self.class.set(wait: wait).perform_later(*arguments)
    true
  end
end
