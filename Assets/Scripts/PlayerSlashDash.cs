using System.Collections;
using UnityEngine;

/// <summary>
/// 베기 애니메이션의 이벤트(OnSlashStart, OnSlashed)를 받아 돌진과 이펙트 출력을 처리한다.
/// 애니메이션 이벤트는 Animator와 같은 오브젝트에만 전달되므로 Player 루트에 붙여야 한다.
/// </summary>
[RequireComponent(typeof(Animator))]
public class PlayerSlashDash : MonoBehaviour
{
    [SerializeField] private Transform target;

    [Header("Dash")]
    [Tooltip("Target 방향으로 돌진하는 거리(m). Target까지의 거리와 무관하게 항상 이만큼 이동한다.")]
    [SerializeField, Min(0f)] private float dashDistance = 5f;
    [Tooltip("돌진에 걸리는 시간(초). OnSlashStart와 OnSlashed의 간격이 약 0.17초이다.")]
    [SerializeField, Min(0f)] private float dashDuration = 0.17f;

    [Header("Slash VFX")]
    [SerializeField] private GameObject slashVfxPrefab;
    [Tooltip("Target 위치를 기준으로 한 이펙트 출력 위치 보정값(월드 좌표). Target의 기준점이 발밑이라 몸 중심 높이로 올린다.")]
    [SerializeField] private Vector3 vfxOffset = new Vector3(0f, 0.9f, 0f);
    [Tooltip("출력한 이펙트를 제거하기까지의 시간(초).")]
    [SerializeField, Min(0f)] private float vfxLifetime = 3f;

    private Coroutine dashRoutine;

    // 애니메이션 이벤트
    private void OnSlashStart()
    {
        if (target == null)
        {
            Debug.LogWarning("Target이 지정되지 않아 돌진하지 않습니다.", this);
            return;
        }

        // 높이 차이는 무시하고 수평으로만 돌진한다.
        Vector3 direction = target.position - transform.position;
        direction.y = 0f;
        direction = direction.sqrMagnitude > 0.0001f ? direction.normalized : transform.forward;

        transform.rotation = Quaternion.LookRotation(direction);

        if (dashRoutine != null)
        {
            StopCoroutine(dashRoutine);
        }
        dashRoutine = StartCoroutine(Dash(direction));
    }

    // 애니메이션 이벤트
    private void OnSlashed()
    {
        if (target == null || slashVfxPrefab == null)
        {
            Debug.LogWarning("Target 또는 Slash Vfx Prefab이 지정되지 않아 이펙트를 출력하지 않습니다.", this);
            return;
        }

        GameObject vfx = Instantiate(slashVfxPrefab, target.position + vfxOffset, transform.rotation);
        Destroy(vfx, vfxLifetime);
    }

    private IEnumerator Dash(Vector3 direction)
    {
        Vector3 start = transform.position;
        Vector3 end = start + direction * dashDistance;

        for (float elapsed = 0f; elapsed < dashDuration; elapsed += Time.deltaTime)
        {
            transform.position = Vector3.Lerp(start, end, elapsed / dashDuration);
            yield return null;
        }

        transform.position = end;
        dashRoutine = null;
    }
}
