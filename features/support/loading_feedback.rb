# frozen_string_literal: true

# Holds a search or generate request open so a @javascript scenario can see the in-flight label.
# The Capybara server runs on another thread; a mutex is visible there, an RSpec stub is not.
module LoadingFeedback
  TIMEOUT = 20

  Gate = Struct.new(:mutex, :cond, :idle, :held, :waiters) do
    def self.build
      new(Mutex.new, ConditionVariable.new, ConditionVariable.new, false, 0)
    end
  end

  # Prepended onto WeekPlanner so generate! pauses even though the request runs off the test thread.
  module PauseGenerate
    def generate!(...)
      LoadingFeedback.while_paused(:generate) { super }
    end
  end


  class << self
    def hold(name)
      gate = gate_for(name)
      gate.mutex.synchronize { gate.held = true }
    end

    def release(name)
      gate = gate_for(name)
      gate.mutex.synchronize do
        gate.held = false
        gate.cond.broadcast
        deadline = monotonic + TIMEOUT
        while gate.waiters.positive?
          remaining = deadline - monotonic
          raise "loading feedback #{name} did not finish within #{TIMEOUT}s" if remaining <= 0

          gate.idle.wait(gate.mutex, remaining)
        end
      end
    end

    def while_paused(name)
      gate = gate_for(name)
      entered = false
      gate.mutex.synchronize do
        next unless gate.held

        entered = true
        gate.waiters += 1
        deadline = monotonic + TIMEOUT
        while gate.held
          remaining = deadline - monotonic
          raise "loading feedback #{name} was held longer than #{TIMEOUT}s" if remaining <= 0

          gate.cond.wait(gate.mutex, remaining)
        end
      end
      yield
    ensure
      if entered
        gate.mutex.synchronize do
          gate.waiters -= 1
          gate.idle.broadcast
        end
      end
    end

    def install_generate_pause!
      singleton = Planner::WeekPlanner.singleton_class
      singleton.prepend(PauseGenerate) unless singleton.ancestors.include?(PauseGenerate)
    end


    private

    def gate_for(name)
      gates[name] ||= Gate.build
    end

    def gates
      @gates ||= {}
    end

    def monotonic
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end

After do
  LoadingFeedback.release(:search)
  LoadingFeedback.release(:generate)
end
